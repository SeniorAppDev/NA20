import '../models/sport_league.dart';
import '../models/team.dart';
import '../models/transfer.dart';
import 'espn_api_service.dart';
import 'the_sports_db_service.dart';

class SearchService {
  static final SearchService _instance = SearchService._();
  static SearchService get instance => _instance;

  SearchService._();

  final _espnService = ESPNAPIService.instance;
  final _sportsDbService = TheSportsDBService.instance;

  // Cache teams per league
  final Map<String, List<Team>> _teamCache = {};

  /// Get initial teams to display (30 teams from top leagues)
  Future<List<Team>> getInitialTeams({SportLeague? filterLeague, int limit = 30}) async {
    final results = <Team>[];

    List<SportLeague> leaguesToSearch;
    if (filterLeague != null) {
      leaguesToSearch = [filterLeague];
    } else {
      // Load from top 5 leagues for initial display
      leaguesToSearch = SupportedLeagues.top5;
    }

    await Future.wait(
      leaguesToSearch.map((league) async {
        final cacheKey = '${league.sport}/${league.league}';
        List<Team> teams;

        if (_teamCache.containsKey(cacheKey)) {
          teams = _teamCache[cacheKey]!;
        } else {
          teams = await _espnService.getTeams(league);
          _teamCache[cacheKey] = teams;
        }

        results.addAll(teams);
      }),
    );

    // Remove duplicates and sort
    final seen = <String>{};
    final unique = <Team>[];
    for (final team in results) {
      if (!seen.contains(team.id)) {
        seen.add(team.id);
        unique.add(team);
      }
    }

    unique.sort((a, b) => a.displayName.compareTo(b.displayName));
    return unique.take(limit).toList();
  }

  Future<List<Team>> searchTeams(String query, {SportLeague? filterLeague}) async {
    if (query.isEmpty) {
      return getInitialTeams(filterLeague: filterLeague);
    }

    final queryLower = query.toLowerCase();
    final results = <Team>[];

    List<SportLeague> leaguesToSearch;
    if (filterLeague != null) {
      leaguesToSearch = [filterLeague];
    } else {
      leaguesToSearch = SupportedLeagues.allMen;
    }

    await Future.wait(
      leaguesToSearch.map((league) async {
        final cacheKey = '${league.sport}/${league.league}';
        List<Team> teams;

        if (_teamCache.containsKey(cacheKey)) {
          teams = _teamCache[cacheKey]!;
        } else {
          teams = await _espnService.getTeams(league);
          _teamCache[cacheKey] = teams;
        }

        for (final team in teams) {
          if (team.displayName.toLowerCase().contains(queryLower) ||
              team.name.toLowerCase().contains(queryLower) ||
              team.abbreviation.toLowerCase().contains(queryLower)) {
            results.add(team);
          }
        }
      }),
    );

    // Remove duplicates and sort
    final seen = <String>{};
    final unique = <Team>[];
    for (final team in results) {
      if (!seen.contains(team.id)) {
        seen.add(team.id);
        unique.add(team);
      }
    }

    unique.sort((a, b) => a.displayName.compareTo(b.displayName));
    return unique;
  }

  Future<List<SportLeague>> searchLeagues(String query) async {
    if (query.isEmpty) return SupportedLeagues.all;

    final queryLower = query.toLowerCase();
    return SupportedLeagues.all.where((league) {
      return league.displayName.toLowerCase().contains(queryLower) ||
          league.shortName.toLowerCase().contains(queryLower) ||
          league.country.toLowerCase().contains(queryLower);
    }).toList();
  }

  /// Get initial popular players to display
  Future<List<PlayerSearchResult>> getInitialPlayers({int limit = 30}) async {
    // Search for popular player names to get initial results
    final popularSearches = [
      'Messi',
      'Ronaldo',
      'Mbappe',
      'Haaland',
      'Bellingham',
      'Vinicius',
      'Salah',
      'Kane',
      'Lewandowski',
      'De Bruyne',
    ];

    final results = <PlayerSearchResult>[];
    final seen = <String>{};

    for (final search in popularSearches) {
      if (results.length >= limit) break;
      final players = await _sportsDbService.searchPlayers(search);
      for (final player in players) {
        if (!seen.contains(player.id) && results.length < limit) {
          seen.add(player.id);
          results.add(player);
        }
      }
    }

    return results;
  }

  Future<List<PlayerSearchResult>> searchPlayers(String query) async {
    if (query.isEmpty) {
      return getInitialPlayers();
    }
    if (query.length < 3) return [];
    return _sportsDbService.searchPlayers(query);
  }

  void clearCache() {
    _teamCache.clear();
  }
}
