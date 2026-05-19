import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/game.dart';

class ESPNMatchDetails {
  final List<ESPNMatchEvent> events;
  final List<ESPNStatistic> statistics;
  final ESPNLineup? homeLineup;
  final ESPNLineup? awayLineup;
  final List<ESPNGoalScorer> goalScorers;
  final List<ESPNMedia> media;
  final String? venueName;
  final String? venueCity;
  final String? referee;
  final String? homeTeamColor;
  final String? awayTeamColor;

  const ESPNMatchDetails({
    this.events = const [],
    this.statistics = const [],
    this.homeLineup,
    this.awayLineup,
    this.goalScorers = const [],
    this.media = const [],
    this.venueName,
    this.venueCity,
    this.referee,
    this.homeTeamColor,
    this.awayTeamColor,
  });
}

class ESPNMatchEvent {
  final String id;
  final String type;
  final int minute;
  final String? addedTime;
  final String? playerName;
  final String? assistName;
  final bool isHomeTeam;
  final String? description;
  final int? homeScore;
  final int? awayScore;

  const ESPNMatchEvent({
    required this.id,
    required this.type,
    required this.minute,
    this.addedTime,
    this.playerName,
    this.assistName,
    required this.isHomeTeam,
    this.description,
    this.homeScore,
    this.awayScore,
  });
}

class ESPNStatistic {
  final String name;
  final String homeValue;
  final String awayValue;

  const ESPNStatistic({
    required this.name,
    required this.homeValue,
    required this.awayValue,
  });
}

class ESPNLineup {
  final String formation;
  final List<ESPNPlayer> starters;
  final List<ESPNPlayer> substitutes;
  final String? coach;

  const ESPNLineup({
    required this.formation,
    required this.starters,
    required this.substitutes,
    this.coach,
  });
}

class ESPNPlayer {
  final String id;
  final String name;
  final String? position;
  final int? jerseyNumber;
  final String? photoURL;

  const ESPNPlayer({
    required this.id,
    required this.name,
    this.position,
    this.jerseyNumber,
    this.photoURL,
  });
}

class ESPNGoalScorer {
  final String playerName;
  final int minute;
  final String? assistName;
  final bool isHomeTeam;
  final int homeScore;
  final int awayScore;

  const ESPNGoalScorer({
    required this.playerName,
    required this.minute,
    this.assistName,
    required this.isHomeTeam,
    required this.homeScore,
    required this.awayScore,
  });
}

class ESPNMedia {
  final String id;
  final String title;
  final String? thumbnailURL;
  final String? videoURL;
  final String? articleURL;
  final String source;
  final bool isVideo;

  const ESPNMedia({
    required this.id,
    required this.title,
    this.thumbnailURL,
    this.videoURL,
    this.articleURL,
    required this.source,
    required this.isVideo,
  });
}

class ESPNService {
  static final ESPNService _instance = ESPNService._();
  static ESPNService get instance => _instance;

  ESPNService._();

  final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  Future<Map<String, dynamic>?> _fetch(String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  /// Get detailed match info from ESPN
  Future<ESPNMatchDetails?> getMatchDetails(Game game) async {
    final url = 'https://site.api.espn.com/apis/site/v2/sports/${game.sport}/${game.league}/summary?event=${game.id}';
    final data = await _fetch(url);
    if (data == null) return null;

    return _parseMatchDetails(data, game);
  }

  ESPNMatchDetails _parseMatchDetails(Map<String, dynamic> json, Game game) {
    final events = <ESPNMatchEvent>[];
    final statistics = <ESPNStatistic>[];
    final goalScorers = <ESPNGoalScorer>[];
    final media = <ESPNMedia>[];
    ESPNLineup? homeLineup;
    ESPNLineup? awayLineup;
    String? venueName;
    String? venueCity;
    String? referee;
    String? homeTeamColor;
    String? awayTeamColor;

    // Get team IDs from header
    String? homeTeamId;
    // ignore: unused_local_variable
    String? awayTeamId;
    if (json['header'] is Map<String, dynamic>) {
      final header = json['header'] as Map<String, dynamic>;
      final competitions = header['competitions'] as List<dynamic>?;
      if (competitions != null && competitions.isNotEmpty) {
        final competition = competitions.first as Map<String, dynamic>;
        final competitors = competition['competitors'] as List<dynamic>?;
        if (competitors != null) {
          for (final c in competitors) {
            final competitor = c as Map<String, dynamic>;
            final homeAway = competitor['homeAway'] as String?;
            final id = competitor['id'] as String? ?? (competitor['team'] as Map<String, dynamic>?)?['id'] as String?;
            final team = competitor['team'] as Map<String, dynamic>?;
            if (homeAway == 'home') {
              homeTeamId = id;
              homeTeamColor = team?['color'] as String?;
            } else {
              awayTeamId = id;
              awayTeamColor = team?['color'] as String?;
            }
          }
        }
        // Get referee
        final officials = competition['officials'] as List<dynamic>?;
        if (officials != null && officials.isNotEmpty) {
          referee = (officials.first as Map<String, dynamic>)['displayName'] as String?;
        }
      }
    }

    // Parse statistics from boxscore
    if (json['boxscore'] is Map<String, dynamic>) {
      final boxscore = json['boxscore'] as Map<String, dynamic>;
      final teams = boxscore['teams'] as List<dynamic>?;
      if (teams != null && teams.length >= 2) {
        final homeStats = _getTeamStats(teams, true);
        final awayStats = _getTeamStats(teams, false);

        // Combine stats
        final statNames = homeStats.keys.toSet()..addAll(awayStats.keys);
        for (final name in statNames) {
          if (homeStats.containsKey(name) || awayStats.containsKey(name)) {
            statistics.add(ESPNStatistic(
              name: name,
              homeValue: homeStats[name] ?? '0',
              awayValue: awayStats[name] ?? '0',
            ));
          }
        }
      }
    }

    // Parse events from plays
    if (json['plays'] is List<dynamic>) {
      final plays = json['plays'] as List<dynamic>;
      for (final play in plays) {
        final p = play as Map<String, dynamic>;
        final type = (p['type'] as Map<String, dynamic>?)?['text'] as String?;
        if (type == null) continue;

        final participants = p['participants'] as List<dynamic>?;
        String? playerName;
        String? assistName;
        if (participants != null && participants.isNotEmpty) {
          playerName = (participants.first as Map<String, dynamic>)['athlete']?['displayName'] as String?;
          if (participants.length > 1) {
            assistName = (participants[1] as Map<String, dynamic>)['athlete']?['displayName'] as String?;
          }
        }

        final clock = p['clock'] as Map<String, dynamic>?;
        // Use clock value (in seconds) like Swift does, divided by 60
        final clockValue = (clock?['value'] as num?)?.toInt();
        final minute = clockValue != null ? clockValue ~/ 60 : (int.tryParse((clock?['displayValue'] as String? ?? '').split(':').first) ?? 0);
        final addedTime = (clock?['stoppage'] as num?)?.toInt();

        final teamId = p['team']?['id'] as String?;
        final isHome = teamId == homeTeamId;

        final scoreValue = p['scoreValue'] as int?;

        events.add(ESPNMatchEvent(
          id: p['id']?.toString() ?? '',
          type: _normalizeEventType(type),
          minute: minute,
          addedTime: addedTime?.toString(),
          playerName: playerName,
          assistName: type.toLowerCase().contains('goal') ? assistName : null,
          isHomeTeam: isHome,
          description: p['text'] as String?,
          homeScore: scoreValue != null && isHome ? (p['homeScore'] as int?) : null,
          awayScore: scoreValue != null && !isHome ? (p['awayScore'] as int?) : null,
        ));
      }
    }

    // Parse ALL events from keyEvents (goals, cards, substitutions, etc.)
    if (json['keyEvents'] is List<dynamic>) {
      final keyEvents = json['keyEvents'] as List<dynamic>;
      // Track running score for events that don't include it
      int runningHome = 0;
      int runningAway = 0;

      for (final event in keyEvents) {
        final e = event as Map<String, dynamic>;
        final typeMap = e['type'] as Map<String, dynamic>?;
        final typeText = typeMap?['text'] as String? ?? '';
        final typeLower = typeText.toLowerCase();

        // Skip non-event items like kickoff, halftime, start 2nd half, end regular time
        if (typeLower.contains('kickoff') || typeLower.contains('halftime') ||
            typeLower.contains('start 2nd') || typeLower.contains('end regular') ||
            typeLower.contains('end of')) continue;

        final participants = e['participants'] as List<dynamic>?;
        String? playerName;
        String? assistName;
        if (participants != null && participants.isNotEmpty) {
          playerName = (participants.first as Map<String, dynamic>)['athlete']?['displayName'] as String?;
          if (participants.length > 1) {
            assistName = (participants[1] as Map<String, dynamic>)['athlete']?['displayName'] as String?;
          }
        }

        final clock = e['clock'] as Map<String, dynamic>?;
        final clockValue = (clock?['value'] as num?)?.toInt();
        final minute = clockValue != null ? clockValue ~/ 60 : (int.tryParse((clock?['displayValue'] as String? ?? '').split(':').first) ?? 0);
        // Parse added time from displayValue like "45'+5'"
        int? addedTime;
        final displayVal = clock?['displayValue'] as String? ?? '';
        final plusMatch = RegExp(r"(\d+)'\+(\d+)'?").firstMatch(displayVal);
        if (plusMatch != null) {
          addedTime = int.tryParse(plusMatch.group(2) ?? '');
        }

        final teamId = (e['team'] as Map<String, dynamic>?)?['id']?.toString();
        final isHome = teamId == homeTeamId;

        final normalizedType = _normalizeEventType(typeText);

        // Track score for goals
        if (normalizedType == 'goal' || normalizedType == 'penalty' || normalizedType == 'ownGoal') {
          if (normalizedType == 'ownGoal') {
            if (isHome) { runningAway++; } else { runningHome++; }
          } else {
            if (isHome) { runningHome++; } else { runningAway++; }
          }
        }

        // Add as full event (not just goal scorer)
        if (events.isEmpty || true) {
          // Always add to events from keyEvents since plays is usually empty
          events.add(ESPNMatchEvent(
            id: e['id']?.toString() ?? '${minute}-$normalizedType',
            type: normalizedType,
            minute: minute,
            addedTime: addedTime?.toString(),
            playerName: playerName,
            assistName: normalizedType == 'substitution' ? assistName : (normalizedType.contains('goal') || normalizedType == 'penalty' ? assistName : null),
            isHomeTeam: isHome,
            description: e['text'] as String? ?? e['shortText'] as String?,
            homeScore: (normalizedType == 'goal' || normalizedType == 'penalty' || normalizedType == 'ownGoal') ? runningHome : null,
            awayScore: (normalizedType == 'goal' || normalizedType == 'penalty' || normalizedType == 'ownGoal') ? runningAway : null,
          ));
        }

        // Also add goals to goalScorers for compatibility
        if (typeLower.contains('goal') || typeLower.contains('penalty')) {
          if (playerName != null) {
            goalScorers.add(ESPNGoalScorer(
              playerName: playerName,
              minute: minute,
              assistName: assistName,
              isHomeTeam: isHome,
              homeScore: runningHome,
              awayScore: runningAway,
            ));
          }
        }
      }
    }

    // Parse lineups from rosters
    if (json['rosters'] is List<dynamic>) {
      final rosters = json['rosters'] as List<dynamic>;
      for (final roster in rosters) {
        final r = roster as Map<String, dynamic>;
        final homeAway = r['homeAway'] as String?;
        final lineup = _parseLineup(r);
        if (homeAway == 'home') {
          homeLineup = lineup;
        } else {
          awayLineup = lineup;
        }
      }
    }

    // Parse videos
    if (json['videos'] is List<dynamic>) {
      final videos = json['videos'] as List<dynamic>;
      for (final video in videos) {
        final v = video as Map<String, dynamic>;
        final links = v['links'] as Map<String, dynamic>?;
        final mobileLink = links?['mobile'] as Map<String, dynamic>?;
        final href = mobileLink?['href'] as String? ?? links?['web']?['href'] as String?;

        final images = v['images'] as List<dynamic>?;
        String? thumbnail;
        if (images != null && images.isNotEmpty) {
          thumbnail = (images.first as Map<String, dynamic>)['url'] as String?;
        }
        // Fallback: check direct thumbnail field or posterImages
        thumbnail ??= v['thumbnail'] as String?;
        final posterImages = v['posterImages'] as Map<String, dynamic>?;
        if (thumbnail == null && posterImages != null) {
          thumbnail = posterImages['full']?['href'] as String? ?? posterImages['default']?['href'] as String?;
        }

        media.add(ESPNMedia(
          id: v['id']?.toString() ?? '',
          title: v['headline'] as String? ?? v['title'] as String? ?? 'Video',
          thumbnailURL: thumbnail,
          videoURL: href,
          source: 'ESPN',
          isVideo: true,
        ));
      }
    }

    // Parse news articles
    if (json['news'] is Map<String, dynamic>) {
      final news = json['news'] as Map<String, dynamic>;
      final articles = news['articles'] as List<dynamic>?;
      if (articles != null) {
        for (final article in articles.take(5)) {
          final a = article as Map<String, dynamic>;
          final images = a['images'] as List<dynamic>?;
          String? thumbnail;
          if (images != null && images.isNotEmpty) {
            thumbnail = (images.first as Map<String, dynamic>)['url'] as String?;
          }

          media.add(ESPNMedia(
            id: 'article-${a['id'] ?? media.length}',
            title: a['headline'] as String? ?? 'Article',
            thumbnailURL: thumbnail,
            articleURL: a['links']?['web']?['href'] as String?,
            source: 'ESPN',
            isVideo: false,
          ));
        }
      }
    }

    // Parse venue
    if (json['gameInfo'] is Map<String, dynamic>) {
      final gameInfo = json['gameInfo'] as Map<String, dynamic>;
      final venue = gameInfo['venue'] as Map<String, dynamic>?;
      if (venue != null) {
        venueName = venue['fullName'] as String? ?? venue['shortName'] as String?;
        final address = venue['address'] as Map<String, dynamic>?;
        venueCity = address?['city'] as String?;
      }
    }

    // Add YouTube highlights search as fallback
    media.add(ESPNMedia(
      id: 'yt-search',
      title: '${game.homeTeam.name} vs ${game.awayTeam.name} - Search Highlights',
      thumbnailURL: null,
      videoURL: 'https://www.youtube.com/results?search_query=${Uri.encodeComponent('${game.homeTeam.name} vs ${game.awayTeam.name} highlights')}',
      source: 'YouTube',
      isVideo: true,
    ));

    return ESPNMatchDetails(
      events: events,
      statistics: statistics,
      homeLineup: homeLineup,
      awayLineup: awayLineup,
      goalScorers: goalScorers,
      media: media,
      venueName: venueName,
      venueCity: venueCity,
      referee: referee,
      homeTeamColor: homeTeamColor,
      awayTeamColor: awayTeamColor,
    );
  }

  Map<String, String> _getTeamStats(List<dynamic> teams, bool isHome) {
    final stats = <String, String>{};
    for (final team in teams) {
      final t = team as Map<String, dynamic>;
      final homeAway = t['homeAway'] as String? ?? (t['team'] as Map<String, dynamic>?)?['homeAway'] as String?;
      if ((homeAway == 'home') == isHome) {
        final teamStats = t['statistics'] as List<dynamic>?;
        if (teamStats != null) {
          for (final stat in teamStats) {
            final s = stat as Map<String, dynamic>;
            final name = s['name'] as String? ?? s['label'] as String?;
            final value = s['displayValue'] as String? ?? s['value']?.toString() ?? '0';
            if (name != null) {
              stats[name] = value;
            }
          }
        }
      }
    }
    return stats;
  }

  String _normalizeEventType(String type) {
    final lower = type.toLowerCase();
    if (lower.contains('goal') && lower.contains('own')) return 'ownGoal';
    if (lower.contains('goal') && lower.contains('penalty')) return 'penalty';
    if (lower.contains('goal')) return 'goal';
    if (lower.contains('red card') || lower.contains('redcard')) return 'redCard';
    if (lower.contains('yellow') && lower.contains('red')) return 'secondYellow';
    if (lower.contains('yellow card') || lower.contains('yellowcard')) return 'yellowCard';
    if (lower.contains('substitution') || lower.contains('sub')) return 'substitution';
    if (lower.contains('var')) return 'var';
    if (lower.contains('penalty') && lower.contains('miss')) return 'missedPenalty';
    return type;
  }

  ESPNLineup? _parseLineup(Map<String, dynamic> roster) {
    final formation = roster['formation'] as String? ?? '';
    final starters = <ESPNPlayer>[];
    final substitutes = <ESPNPlayer>[];
    String? coach;

    final entries = roster['roster'] as List<dynamic>?;
    if (entries != null) {
      for (final entry in entries) {
        final e = entry as Map<String, dynamic>;
        final athlete = e['athlete'] as Map<String, dynamic>?;
        if (athlete == null) continue;

        // Handle position - can be String or Map
        String? position;
        final ePos = e['position'];
        if (ePos is String) {
          position = ePos;
        } else if (ePos is Map<String, dynamic>) {
          position = ePos['abbreviation'] as String? ?? ePos['name'] as String?;
        }
        final athletePos = athlete['position'];
        if (position == null && athletePos is Map<String, dynamic>) {
          position = athletePos['abbreviation'] as String? ?? athletePos['name'] as String?;
        } else if (position == null && athletePos is String) {
          position = athletePos;
        }

        final player = ESPNPlayer(
          id: athlete['id']?.toString() ?? '',
          name: athlete['displayName'] as String? ?? athlete['shortName'] as String? ?? '',
          position: position,
          jerseyNumber: int.tryParse(athlete['jersey']?.toString() ?? ''),
          photoURL: athlete['headshot']?['href'] as String?,
        );

        final starter = e['starter'] as bool? ?? false;
        if (starter) {
          starters.add(player);
        } else {
          substitutes.add(player);
        }
      }
    }

    // Get coach
    final coachData = roster['coach'] as List<dynamic>?;
    if (coachData != null && coachData.isNotEmpty) {
      coach = (coachData.first as Map<String, dynamic>)['displayName'] as String?;
    }

    if (starters.isEmpty) return null;

    return ESPNLineup(
      formation: formation,
      starters: starters,
      substitutes: substitutes,
      coach: coach,
    );
  }
}
