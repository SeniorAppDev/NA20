import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/sport_league.dart';
import '../models/game.dart';
import '../models/team.dart';
import '../models/article.dart';
import '../models/standing.dart';
import '../models/league_leader.dart';

class ESPNAPIService {
  static final ESPNAPIService _instance = ESPNAPIService._();
  static ESPNAPIService get instance => _instance;

  final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  ESPNAPIService._();

  Future<Map<String, dynamic>> _fetch(String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception('Failed to fetch: ${response.statusCode}');
    } catch (e) {
      rethrow;
    }
  }

  // MARK: - Scoreboard

  Future<Map<String, dynamic>> getScoreboard(SportLeague league, {String? date}) async {
    final url = date != null ? league.scoreboardURLForDate(date) : league.scoreboardURL;
    return _fetch(url);
  }

  Future<String?> getLeagueLogo(String sport, String league) async {
    final sportLeague = SupportedLeagues.all.firstWhere(
      (l) => l.sport == sport && l.league == league,
      orElse: () => SupportedLeagues.epl,
    );

    try {
      final data = await getScoreboard(sportLeague);
      final leagues = data['leagues'] as List<dynamic>?;
      if (leagues != null && leagues.isNotEmpty) {
        final firstLeague = leagues.first as Map<String, dynamic>;
        final logos = firstLeague['logos'] as List<dynamic>?;
        if (logos != null && logos.isNotEmpty) {
          return (logos.first as Map<String, dynamic>)['href'] as String?;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<Game>> getGamesForDate(DateTime date) async {
    final dateStr = _formatDate(date);
    final games = <Game>[];

    await Future.wait(
      SupportedLeagues.allWithCups.map((league) async {
        try {
          final data = await getScoreboard(league, date: dateStr);
          final leagueLogoURL = _extractLeagueLogo(data);
          final events = data['events'] as List<dynamic>? ?? [];
          for (final event in events) {
            final game = Game.fromESPN(
              event as Map<String, dynamic>,
              leagueName: league.displayName,
              leagueLogoURL: leagueLogoURL,
              sport: league.sport,
              league: league.league,
            );
            if (game != null) games.add(game);
          }
        } catch (_) {}
      }),
    );

    games.sort((a, b) => a.date.compareTo(b.date));
    return games;
  }

  String? _extractLeagueLogo(Map<String, dynamic> data) {
    final leagues = data['leagues'] as List<dynamic>?;
    if (leagues != null && leagues.isNotEmpty) {
      final firstLeague = leagues.first as Map<String, dynamic>;
      final logos = firstLeague['logos'] as List<dynamic>?;
      if (logos != null && logos.isNotEmpty) {
        return (logos.first as Map<String, dynamic>)['href'] as String?;
      }
    }
    return null;
  }

  String _formatDate(DateTime date) {
    return '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  }

  // MARK: - Teams

  Future<List<Team>> getTeams(SportLeague league) async {
    try {
      final data = await _fetch(league.teamsURL);
      final sports = data['sports'] as List<dynamic>? ?? [];
      if (sports.isEmpty) return [];
      final leagues = (sports.first as Map<String, dynamic>)['leagues'] as List<dynamic>? ?? [];
      if (leagues.isEmpty) return [];
      final teams = (leagues.first as Map<String, dynamic>)['teams'] as List<dynamic>? ?? [];

      return teams
          .map((t) => Team.fromESPN(t as Map<String, dynamic>, sport: league.sport, league: league.league))
          .whereType<Team>()
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> getTeamDetail(SportLeague league, String teamId) async {
    try {
      return await _fetch(league.teamDetailURL(teamId));
    } catch (e) {
      return null;
    }
  }

  Future<String?> findTeamId(SportLeague league, String teamName) async {
    final teams = await getTeams(league);
    final normalised = teamName.toLowerCase();
    final normWords = normalised.split(' ').toSet();

    for (final team in teams) {
      final display = team.displayName.toLowerCase();
      final name = team.name.toLowerCase();
      final abbr = team.abbreviation.toLowerCase();

      if (display == normalised || name == normalised ||
          display.contains(normalised) || normalised.contains(display)) {
        // Extract raw ID from composite ID (sport-league-rawId)
        final parts = team.id.split('-');
        return parts.length >= 3 ? parts.sublist(2).join('-') : team.id;
      }

      if (abbr.isNotEmpty && normalised.startsWith(abbr)) {
        final parts = team.id.split('-');
        return parts.length >= 3 ? parts.sublist(2).join('-') : team.id;
      }

      final espnWords = display.split(' ').toSet();
      if (normWords.isNotEmpty && espnWords.isNotEmpty) {
        if (normWords.every((w) => espnWords.contains(w)) ||
            espnWords.every((w) => normWords.contains(w))) {
          final parts = team.id.split('-');
          return parts.length >= 3 ? parts.sublist(2).join('-') : team.id;
        }
      }
    }
    return null;
  }

  // MARK: - Team Fixtures

  Future<List<Game>> getTeamFixtures(SportLeague league, String teamName) async {
    final espnId = await findTeamId(league, teamName);
    if (espnId == null) return [];

    return getTeamSchedule(league, espnId);
  }

  Future<List<Game>> getTeamSchedule(SportLeague league, String espnTeamId) async {
    final scheduleURL =
        'https://site.api.espn.com/apis/site/v2/sports/${league.sport}/${league.league}/teams/$espnTeamId/schedule';

    final games = <Game>[];
    final seenIds = <String>{};
    String? leagueLogoURL;

    // Fetch schedule data
    try {
      final scheduleData = await _fetch(scheduleURL);

      // Extract league logo from schedule response
      final leaguesData = scheduleData['leagues'] as List<dynamic>?;
      if (leaguesData != null && leaguesData.isNotEmpty) {
        final firstLeague = leaguesData.first as Map<String, dynamic>;
        final logos = firstLeague['logos'] as List<dynamic>?;
        if (logos != null && logos.isNotEmpty) {
          leagueLogoURL = (logos.first as Map<String, dynamic>)['href'] as String?;
        }
      }

      // Parse events from schedule
      final events = scheduleData['events'] as List<dynamic>? ?? [];
      for (final event in events) {
        final game = Game.fromESPN(
          event as Map<String, dynamic>,
          leagueName: league.displayName,
          leagueLogoURL: leagueLogoURL,
          sport: league.sport,
          league: league.league,
        );
        if (game != null && !seenIds.contains(game.id)) {
          games.add(game);
          seenIds.add(game.id);
        }
      }

      // Also check for team-specific structure (some APIs nest under 'team')
      final teamData = scheduleData['team'] as Map<String, dynamic>?;
      if (teamData != null) {
        final teamEvents = teamData['events'] as List<dynamic>? ?? [];
        for (final event in teamEvents) {
          final game = Game.fromESPN(
            event as Map<String, dynamic>,
            leagueName: league.displayName,
            leagueLogoURL: leagueLogoURL,
            sport: league.sport,
            league: league.league,
          );
          if (game != null && !seenIds.contains(game.id)) {
            games.add(game);
            seenIds.add(game.id);
          }
        }
      }
    } catch (_) {
      // Schedule fetch failed, continue with scoreboard
    }

    // Also fetch from scoreboard for recent + upcoming matches (like Swift)
    // Include past 7 days to catch recent results and 90 days ahead for upcoming
    try {
      final now = DateTime.now();
      final past = now.subtract(const Duration(days: 7));
      final future = now.add(const Duration(days: 90));
      final dateRange = '${_formatDate(past)}-${_formatDate(future)}';

      final scoreboardData = await getScoreboard(league, date: dateRange);

      leagueLogoURL ??= _extractLeagueLogo(scoreboardData);

      final scoreboardEvents = scoreboardData['events'] as List<dynamic>? ?? [];

      for (final event in scoreboardEvents) {
        final eventMap = event as Map<String, dynamic>;
        final competitions = eventMap['competitions'] as List<dynamic>? ?? [];
        if (competitions.isEmpty) continue;
        final competitors = (competitions.first as Map<String, dynamic>)['competitors'] as List<dynamic>? ?? [];

        // Extract team IDs - handle both Map and String formats
        final teamIds = <String>[];
        for (final c in competitors) {
          final comp = c as Map<String, dynamic>;
          final teamData = comp['team'];
          if (teamData is Map<String, dynamic>) {
            final id = teamData['id']?.toString();
            if (id != null) teamIds.add(id);
          }
        }

        if (!teamIds.contains(espnTeamId)) continue;

        final game = Game.fromESPN(
          eventMap,
          leagueName: league.displayName,
          leagueLogoURL: leagueLogoURL,
          sport: league.sport,
          league: league.league,
        );
        if (game != null && !seenIds.contains(game.id)) {
          games.add(game);
          seenIds.add(game.id);
        }
      }
    } catch (_) {
      // Scoreboard fetch failed
    }

    games.sort((a, b) => a.date.compareTo(b.date));
    return games;
  }

  // MARK: - Standings

  Future<List<StandingEntry>> getStandings(SportLeague league) async {
    try {
      final data = await _fetch(league.standingsURL);
      final entries = <StandingEntry>[];

      // Try children format first
      final children = data['children'] as List<dynamic>? ?? [];
      for (final child in children) {
        final standings = (child as Map<String, dynamic>)['standings'] as Map<String, dynamic>? ?? {};
        final rawEntries = standings['entries'] as List<dynamic>? ?? [];
        entries.addAll(rawEntries.map((e) => StandingEntry.fromESPN(e as Map<String, dynamic>)).whereType<StandingEntry>());
      }

      // If empty, try top-level standings
      if (entries.isEmpty) {
        final standings = data['standings'] as Map<String, dynamic>? ?? data;
        final rawEntries = standings['entries'] as List<dynamic>? ?? [];
        entries.addAll(rawEntries.map((e) => StandingEntry.fromESPN(e as Map<String, dynamic>)).whereType<StandingEntry>());
      }

      entries.sort((a, b) => a.position.compareTo(b.position));
      return entries;
    } catch (e) {
      return [];
    }
  }

  // MARK: - News

  Future<List<Article>> getNews(SportLeague league, {int limit = 25}) async {
    try {
      final data = await _fetch('${league.newsURL}?limit=$limit');
      final articles = data['articles'] as List<dynamic>? ?? [];
      return articles
          .map((a) => Article.fromESPN(
                a as Map<String, dynamic>,
                leagueName: league.displayName,
                sport: league.sport,
                league: league.league,
              ))
          .whereType<Article>()
          .toList();
    } catch (e) {
      return [];
    }
  }

  Future<List<Article>> getAllSportsNews({int limitPerLeague = 25}) async {
    final articles = <Article>[];

    await Future.wait(
      SupportedLeagues.all.map((league) async {
        try {
          final leagueArticles = await getNews(league, limit: limitPerLeague);
          articles.addAll(leagueArticles);
        } catch (_) {}
      }),
    );

    articles.sort((a, b) => (b.published ?? DateTime(1970)).compareTo(a.published ?? DateTime(1970)));
    return articles;
  }

  // MARK: - Team Roster

  Future<List<Map<String, dynamic>>> getTeamRoster(SportLeague league, String espnTeamId) async {
    try {
      final url =
          'https://site.api.espn.com/apis/site/v2/sports/${league.sport}/${league.league}/teams/$espnTeamId/roster';
      final data = await _fetch(url);
      final athletes = data['athletes'] as List<dynamic>? ?? [];

      // Check if grouped format
      if (athletes.isNotEmpty && (athletes.first as Map<String, dynamic>).containsKey('items')) {
        return athletes.expand((group) {
          return ((group as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
              .cast<Map<String, dynamic>>();
        }).toList();
      }

      return athletes.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  // MARK: - League Leaders (Top Scorers, Assists)

  Future<Map<String, List<LeagueLeader>>> getLeagueLeaders(SportLeague league) async {
    final scorers = <LeagueLeader>[];
    final assisters = <LeagueLeader>[];

    try {
      final url = 'https://site.api.espn.com/apis/site/v2/sports/${league.sport}/${league.league}/leaders';
      final data = await _fetch(url);

      final categories = data['leaders'] as List<dynamic>? ?? [];
      for (final category in categories) {
        final catMap = category as Map<String, dynamic>;
        final catName = catMap['name'] as String? ?? '';
        final leaders = catMap['leaders'] as List<dynamic>? ?? [];
        final parsed = leaders.map((l) => LeagueLeader.fromESPN(l as Map<String, dynamic>)).toList();

        if (catName.toLowerCase().contains('goal') || catName.toLowerCase() == 'scoring') {
          scorers.addAll(parsed);
        } else if (catName.toLowerCase().contains('assist')) {
          assisters.addAll(parsed);
        }
      }
    } catch (_) {}

    return {
      'scorers': scorers,
      'assists': assisters,
    };
  }
}
