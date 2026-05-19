import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/game.dart';
import '../models/sport_league.dart';
import 'localizer.dart';
import 'storage_service.dart';
import 'espn_api_service.dart';

/// Drawable resource name (without `@drawable/` prefix) used as the small
/// notification icon. Lives at android/app/src/main/res/drawable/ic_stat_notify.xml.
const String _kNotificationIcon = 'ic_stat_notify';

/// Substitute named placeholders like `{home}` / `{hs}` in a localized template.
String _fmt(String template, Map<String, String> params) {
  var out = template;
  params.forEach((key, value) {
    out = out.replaceAll('{$key}', value);
  });
  return out;
}

/// Polls ESPN for live match data and fires local notifications for
/// goals, kickoff, halftime, and fulltime events.
/// Direct port of the Swift MatchNotificationService (minus Live Activities).
class MatchNotificationService {
  static final MatchNotificationService _instance = MatchNotificationService._();
  static MatchNotificationService get instance => _instance;

  final StorageService _storage = StorageService.instance;
  final ESPNAPIService _api = ESPNAPIService.instance;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // State tracking (matching Swift)
  final Map<String, String> _lastKnownScores = {}; // gameId -> "home-away"
  final Map<String, String> _lastKnownStatus = {}; // gameId -> status

  // Polling
  Timer? _pollingTimer;
  bool _isPolling = false;

  // Authorization cache
  bool _isNotificationAuthorized = false;

  MatchNotificationService._();

  // MARK: - Initialization

  Future<void> init() async {
    tz.initializeTimeZones();

    const androidSettings =
        AndroidInitializationSettings(_kNotificationIcon);
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    await _notifications.initialize(initSettings);
    await _refreshAuthorizationStatus();
  }

  // MARK: - Authorization

  Future<void> _refreshAuthorizationStatus() async {
    final status = await Permission.notification.status;
    _isNotificationAuthorized = status.isGranted;
  }

  // MARK: - Notification ID helper

  /// flutter_local_notifications requires int IDs; derive from string identifier.
  int _idFromString(String identifier) {
    return identifier.hashCode & 0x7FFFFFFF;
  }

  // MARK: - Pre-Match Notifications

  Future<void> schedulePreMatchNotifications(List<Game> games) async {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyMatchReminder) return;

    final espnIds = _espnIdsForNotificationTeams();
    final leagueKeys = _storage.notificationLeagues.toSet();

    if (espnIds.isEmpty && leagueKeys.isEmpty) return;

    for (final game in games) {
      if (!game.isScheduled) continue;

      final homeMatch = espnIds.contains(game.homeTeam.id);
      final awayMatch = espnIds.contains(game.awayTeam.id);
      final leagueMatch =
          leagueKeys.contains('${game.sport}/${game.league}');
      if (!homeMatch && !awayMatch && !leagueMatch) continue;

      // Schedule 15 minutes before kickoff
      final triggerDate = game.date.subtract(const Duration(minutes: 15));
      if (triggerDate.isBefore(DateTime.now())) continue;

      final scheduledTime = tz.TZDateTime.from(triggerDate, tz.local);
      final l = Localizer.instance;

      await _notifications.zonedSchedule(
        _idFromString('prematch-${game.id}'),
        l.t('push.prematch.title'),
        _fmt(l.t('push.prematch.body'), {
          'home': game.homeTeam.name,
          'away': game.awayTeam.name,
        }),
        scheduledTime,
        const NotificationDetails(
          iOS: DarwinNotificationDetails(sound: 'default'),
          android: AndroidNotificationDetails(
            'match_reminders',
            'Match Reminders',
            importance: Importance.high,
            priority: Priority.high,
            icon: _kNotificationIcon,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  Future<void> scheduleMatchNotification(Game game) async {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyMatchReminder) return;
    if (!game.isScheduled) return;

    final triggerDate = game.date.subtract(const Duration(minutes: 15));
    if (triggerDate.isBefore(DateTime.now())) return;

    final scheduledTime = tz.TZDateTime.from(triggerDate, tz.local);
    final l = Localizer.instance;

    await _notifications.zonedSchedule(
      _idFromString('prematch-${game.id}'),
      l.t('push.prematch.title'),
      _fmt(l.t('push.prematch.body'), {
        'home': game.homeTeam.name,
        'away': game.awayTeam.name,
      }),
      scheduledTime,
      const NotificationDetails(
        iOS: DarwinNotificationDetails(sound: 'default'),
        android: AndroidNotificationDetails(
          'match_reminders',
          'Match Reminders',
          importance: Importance.high,
          priority: Priority.high,
          icon: _kNotificationIcon,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelMatchNotification(String gameId) async {
    await _notifications.cancel(_idFromString('prematch-$gameId'));
  }

  // MARK: - Process Live Games

  void processLiveGames(List<Game> games) {
    final espnIds = _espnIdsForNotificationTeams();
    final matchIds = _storage.notificationMatches.toSet();
    final leagueKeys = _storage.notificationLeagues.toSet();

    for (final game in games) {
      final teamMatch = espnIds.contains(game.homeTeam.id) ||
          espnIds.contains(game.awayTeam.id);
      final matchMatch = matchIds.contains(game.id);
      final leagueMatch =
          leagueKeys.contains('${game.sport}/${game.league}');
      if (!teamMatch && !matchMatch && !leagueMatch) continue;

      final homeScore = int.tryParse(game.homeTeam.score ?? '0') ?? 0;
      final awayScore = int.tryParse(game.awayTeam.score ?? '0') ?? 0;
      final currentStatus = game.statusDetail.toLowerCase();
      final isFirstSighting = !_lastKnownStatus.containsKey(game.id);

      if (game.isLive) {
        if (isFirstSighting) {
          // First time seeing this game - just record state, don't notify
          _lastKnownScores[game.id] = '$homeScore-$awayScore';
          _lastKnownStatus[game.id] = currentStatus;
          continue;
        }

        // Detect kickoff (transition from scheduled to live)
        if (_lastKnownStatus[game.id] == 'scheduled') {
          _fireKickOffNotification(game);
        }

        // Detect halftime
        final lastStatus = _lastKnownStatus[game.id] ?? '';
        final isNowHalftime = currentStatus.contains('halftime') ||
            currentStatus.contains('ht') ||
            currentStatus == 'half';
        final wasNotHalftime = !lastStatus.contains('halftime') &&
            !lastStatus.contains('ht') &&
            lastStatus != 'half';
        if (isNowHalftime && wasNotHalftime) {
          _fireHalfTimeNotification(game, homeScore, awayScore);
        }

        // Detect goals
        final lastScoreStr = _lastKnownScores[game.id];
        if (lastScoreStr != null) {
          final parts = lastScoreStr.split('-');
          if (parts.length == 2) {
            final lastHome = int.tryParse(parts[0]);
            final lastAway = int.tryParse(parts[1]);
            if (lastHome != null && lastAway != null) {
              if (homeScore > lastHome) {
                _fireGoalNotification(
                    game.homeTeam.name, game, homeScore, awayScore);
              }
              if (awayScore > lastAway) {
                _fireGoalNotification(
                    game.awayTeam.name, game, homeScore, awayScore);
              }
            }
          }
        }

        _lastKnownScores[game.id] = '$homeScore-$awayScore';
        _lastKnownStatus[game.id] = currentStatus;
      } else if (game.isFinal) {
        _lastKnownScores[game.id] = '$homeScore-$awayScore';

        if (isFirstSighting) {
          // Already finished when we first see it - just record, don't notify
          _lastKnownStatus[game.id] = 'final_notified';
          continue;
        }

        // Fire full-time notification (only once, for games we were tracking live)
        if (_lastKnownStatus[game.id] != 'final_notified') {
          _fireFullTimeNotification(game, homeScore, awayScore);
        }
        _lastKnownStatus[game.id] = 'final_notified';
      } else if (game.isScheduled && isFirstSighting) {
        // Record scheduled games so we can detect kickoff later
        _lastKnownStatus[game.id] = 'scheduled';
      }
    }
  }

  // MARK: - Match Event Notifications

  void _fireKickOffNotification(Game game) {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyKickOff) return;

    final l = Localizer.instance;
    _showNotification(
      id: 'kickoff-${game.id}',
      title: l.t('push.kickoff.title'),
      body: _fmt(l.t('push.kickoff.body'), {
        'home': game.homeTeam.name,
        'away': game.awayTeam.name,
      }),
    );
  }

  void _fireGoalNotification(
      String team, Game game, int homeScore, int awayScore) {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyGoals) return;

    final l = Localizer.instance;
    _showNotification(
      id: 'goal-${game.id}-$homeScore-$awayScore',
      title: l.t('push.goal.title'),
      body: _fmt(l.t('push.goal.body'), {
        'team': team,
        'home': game.homeTeam.name,
        'away': game.awayTeam.name,
        'hs': '$homeScore',
        'as': '$awayScore',
      }),
    );
  }

  void _fireHalfTimeNotification(Game game, int homeScore, int awayScore) {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyHalfTime) return;

    final l = Localizer.instance;
    _showNotification(
      id: 'halftime-${game.id}',
      title: l.t('push.halftime.title'),
      body: _fmt(l.t('push.halftime.body'), {
        'home': game.homeTeam.name,
        'away': game.awayTeam.name,
        'hs': '$homeScore',
        'as': '$awayScore',
      }),
    );
  }

  void _fireFullTimeNotification(Game game, int homeScore, int awayScore) {
    if (!_isNotificationAuthorized ||
        !_storage.notificationsEnabled ||
        !_storage.notifyFullTime) return;

    final l = Localizer.instance;
    _showNotification(
      id: 'fulltime-${game.id}',
      title: l.t('push.fulltime.title'),
      body: _fmt(l.t('push.fulltime.body'), {
        'home': game.homeTeam.name,
        'away': game.awayTeam.name,
        'hs': '$homeScore',
        'as': '$awayScore',
      }),
    );
  }

  // MARK: - Show Notification Helper

  Future<void> _showNotification({
    required String id,
    required String title,
    required String body,
  }) async {
    if (_storage.delayNotifications) {
      // Delay by 30 seconds for spoiler avoidance
      final scheduledTime =
          tz.TZDateTime.now(tz.local).add(const Duration(seconds: 30));
      await _notifications.zonedSchedule(
        _idFromString(id),
        title,
        body,
        scheduledTime,
        const NotificationDetails(
          iOS: DarwinNotificationDetails(sound: 'default'),
          android: AndroidNotificationDetails(
            'match_events',
            'Match Events',
            importance: Importance.high,
            priority: Priority.high,
            icon: _kNotificationIcon,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } else {
      // Show immediately
      await _notifications.show(
        _idFromString(id),
        title,
        body,
        const NotificationDetails(
          iOS: DarwinNotificationDetails(sound: 'default'),
          android: AndroidNotificationDetails(
            'match_events',
            'Match Events',
            importance: Importance.high,
            priority: Priority.high,
            icon: _kNotificationIcon,
          ),
        ),
      );
    }
  }

  // MARK: - Polling

  void startPolling() {
    if (_isPolling) return;
    _isPolling = true;

    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _pollOnce();
    });

    // Immediate first poll
    _pollOnce();
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isPolling = false;
  }

  Future<void> _pollOnce() async {
    await _refreshAuthorizationStatus();
    final games = await refreshScores();
    processLiveGames(games);
  }

  // MARK: - Fetch Scores for Notification-Enabled Teams & Leagues

  Future<List<Game>> refreshScores() async {
    final notificationTeamDicts = _storage.followedTeams.where((teamDict) {
      final teamId = teamDict['id'];
      if (teamId == null) return false;
      return _storage.isTeamNotificationEnabled(teamId);
    }).toList();

    final notificationLeagueKeys = _storage.notificationLeagues;

    if (notificationTeamDicts.isEmpty && notificationLeagueKeys.isEmpty) {
      return [];
    }

    final allGames = <Game>[];
    final seenIds = <String>{};

    // Fetch team schedules in parallel
    final teamFutures = <Future<List<Game>>>[];
    for (final teamDict in notificationTeamDicts) {
      final sport = teamDict['sport'] ?? '';
      final league = teamDict['league'] ?? '';
      final teamId = teamDict['id'] ?? '';

      final sportLeague = SupportedLeagues.all.cast<SportLeague?>().firstWhere(
            (sl) => sl!.sport == sport && sl.league == league,
            orElse: () => null,
          );
      if (sportLeague == null) continue;

      final prefix = '$sport-$league-';
      final espnId =
          teamId.startsWith(prefix) ? teamId.substring(prefix.length) : teamId;

      teamFutures.add(
        _api.getTeamSchedule(sportLeague, espnId).catchError((_) => <Game>[]),
      );
    }

    final teamBatches = await Future.wait(teamFutures);
    for (final batch in teamBatches) {
      for (final game in batch) {
        if (!seenIds.contains(game.id)) {
          seenIds.add(game.id);
          allGames.add(game);
        }
      }
    }

    // Fetch league scoreboards in parallel
    final leagueFutures = <Future<List<Game>>>[];
    for (final leagueKey in notificationLeagueKeys) {
      final parts = leagueKey.split('/');
      if (parts.length != 2) continue;
      final sport = parts[0];
      final league = parts[1];

      final sportLeague = SupportedLeagues.all.cast<SportLeague?>().firstWhere(
            (sl) => sl!.sport == sport && sl.league == league,
            orElse: () => null,
          );
      if (sportLeague == null) continue;

      leagueFutures.add(_fetchLeagueScoreboard(sportLeague));
    }

    final leagueBatches = await Future.wait(leagueFutures);
    for (final batch in leagueBatches) {
      for (final game in batch) {
        if (!seenIds.contains(game.id)) {
          seenIds.add(game.id);
          allGames.add(game);
        }
      }
    }

    allGames.sort((a, b) => a.date.compareTo(b.date));
    return allGames;
  }

  Future<List<Game>> _fetchLeagueScoreboard(SportLeague sportLeague) async {
    try {
      final data = await _api.getScoreboard(sportLeague);
      final events = data['events'] as List<dynamic>? ?? [];
      return events
          .map((event) => Game.fromESPN(
                event as Map<String, dynamic>,
                leagueName: sportLeague.displayName,
                leagueLogoURL: null,
                sport: sportLeague.sport,
                league: sportLeague.league,
              ))
          .whereType<Game>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  // MARK: - Helpers

  /// Build a set of raw ESPN team IDs from notification-enabled teams.
  Set<String> _espnIdsForNotificationTeams() {
    final ids = <String>{};
    for (final teamDict in _storage.followedTeams) {
      final teamId = teamDict['id'];
      if (teamId == null || !_storage.isTeamNotificationEnabled(teamId)) {
        continue;
      }
      final sport = teamDict['sport'] ?? '';
      final league = teamDict['league'] ?? '';
      final prefix = '$sport-$league-';
      final espnId =
          teamId.startsWith(prefix) ? teamId.substring(prefix.length) : teamId;
      ids.add(espnId);
    }
    return ids;
  }
}
