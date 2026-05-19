import 'dart:convert';
import 'package:http/http.dart' as http;

class FotMobService {
  static final FotMobService _instance = FotMobService._();
  static FotMobService get instance => _instance;

  FotMobService._();

  static const String _baseURL = 'https://www.fotmob.com/api';
  final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  // Cache for player IDs to avoid repeated searches
  final Map<String, int> _playerIdCache = {};

  Future<Map<String, dynamic>?> _fetch(String url) async {
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
          'Accept': 'application/json',
        },
      ).timeout(_timeout);
      if (response.statusCode == 200) {
        final body = response.body;
        if (body.isEmpty || body == 'null') return null;
        return jsonDecode(body) as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  Future<List<dynamic>?> _fetchList(String url) async {
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
          'Accept': 'application/json',
        },
      ).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as List<dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  /// Search for a player by name and return their FotMob ID
  Future<int?> searchPlayerId(String playerName) async {
    // Check cache first
    final cacheKey = playerName.toLowerCase().trim();
    if (_playerIdCache.containsKey(cacheKey)) {
      return _playerIdCache[cacheKey];
    }

    // Search FotMob API
    final encodedName = Uri.encodeComponent(playerName);
    final url = '$_baseURL/search/suggest?term=$encodedName';
    final data = await _fetchList(url);

    if (data == null || data.isEmpty) return null;

    // Parse search results - look for player type suggestions
    for (final category in data) {
      final suggestions = category['suggestions'] as List<dynamic>?;
      if (suggestions == null) continue;

      for (final suggestion in suggestions) {
        final type = suggestion['type'] as String?;
        if (type == 'player') {
          final idValue = suggestion['id'];
          int? playerId;
          if (idValue is int) {
            playerId = idValue;
          } else if (idValue is String) {
            playerId = int.tryParse(idValue);
          }

          if (playerId != null) {
            // Cache the result
            _playerIdCache[cacheKey] = playerId;
            return playerId;
          }
        }
      }
    }

    return null;
  }

  /// Get player data by ID
  Future<FotMobPlayerData?> getPlayerData(int playerId) async {
    final url = '$_baseURL/playerData?id=$playerId';
    final data = await _fetch(url);
    if (data == null) return null;

    return FotMobPlayerData.fromJson(data);
  }

  /// Get player data by name - searches dynamically for ANY player
  Future<FotMobPlayerData?> getPlayerByName(String playerName) async {
    final playerId = await searchPlayerId(playerName);
    if (playerId == null) return null;
    return getPlayerData(playerId);
  }

  // MARK: - League Stats

  // Cache for league IDs to avoid repeated searches
  final Map<String, int> _leagueIdCache = {};

  /// Search for a league by name and return its FotMob ID
  Future<int?> searchLeagueId(String leagueName, {String? countryCode}) async {
    final cacheKey = '${leagueName.toLowerCase()}_${countryCode ?? ''}'.trim();
    if (_leagueIdCache.containsKey(cacheKey)) {
      return _leagueIdCache[cacheKey];
    }

    final encodedName = Uri.encodeComponent(leagueName);
    final url = '$_baseURL/search/suggest?term=$encodedName';
    final data = await _fetchList(url);

    if (data == null || data.isEmpty) return null;

    // Search through results for league type
    for (final category in data) {
      final suggestions = category['suggestions'] as List<dynamic>?;
      if (suggestions == null) continue;

      for (final suggestion in suggestions) {
        final type = suggestion['type'] as String?;
        if (type != 'league') continue;

        final idValue = suggestion['id'];
        int? leagueId;
        if (idValue is int) {
          leagueId = idValue;
        } else if (idValue is String) {
          leagueId = int.tryParse(idValue);
        }

        if (leagueId == null) continue;

        // If country code specified, match it
        if (countryCode != null) {
          final ccode = suggestion['ccode'] as String?;
          if (ccode?.toUpperCase() == countryCode.toUpperCase()) {
            _leagueIdCache[cacheKey] = leagueId;
            return leagueId;
          }
        } else {
          // Return first match if no country code specified
          _leagueIdCache[cacheKey] = leagueId;
          return leagueId;
        }
      }
    }

    // If country code was specified but not found, try without it
    if (countryCode != null) {
      return searchLeagueId(leagueName);
    }

    return null;
  }

  /// Get league data by searching for the league name dynamically
  Future<FotMobLeagueStats?> getLeagueStatsByName(String leagueName, {String? countryCode}) async {
    final leagueId = await searchLeagueId(leagueName, countryCode: countryCode);
    if (leagueId == null) return null;

    final url = '$_baseURL/leagues?id=$leagueId';
    final data = await _fetch(url);
    if (data == null) return null;

    // Extract fetchAllUrl for full player lists
    final stats = data['stats'] as Map<String, dynamic>?;
    final players = stats?['players'] as List<dynamic>? ?? [];

    String? scorersUrl;
    String? assistsUrl;

    for (final category in players) {
      final cat = category as Map<String, dynamic>;
      final header = cat['header'] as String? ?? '';
      final fetchAllUrl = cat['fetchAllUrl'] as String?;

      if (header == 'Top scorer' && fetchAllUrl != null) {
        scorersUrl = fetchAllUrl;
      } else if (header == 'Assists' && fetchAllUrl != null) {
        assistsUrl = fetchAllUrl;
      }
    }

    // Fetch full player lists from fetchAllUrl
    final topScorers = scorersUrl != null
        ? await _fetchFullPlayerStats(scorersUrl)
        : <FotMobLeaguePlayer>[];
    final topAssists = assistsUrl != null
        ? await _fetchFullPlayerStats(assistsUrl)
        : <FotMobLeaguePlayer>[];

    return FotMobLeagueStats(
      topScorers: topScorers,
      topAssists: topAssists,
    );
  }

  /// Fetch full player stats from fetchAllUrl
  Future<List<FotMobLeaguePlayer>> _fetchFullPlayerStats(String url) async {
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
          'Accept': 'application/json',
          'Accept-Encoding': 'gzip, deflate',
        },
      ).timeout(_timeout);

      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final topLists = data['TopLists'] as List<dynamic>? ?? [];
      if (topLists.isEmpty) return [];

      final statList = (topLists.first as Map<String, dynamic>)['StatList'] as List<dynamic>? ?? [];

      return statList.map((p) {
        final player = p as Map<String, dynamic>;
        final playerId = player['ParticiantId'] as int?; // Note: API has typo "Particiant"
        if (playerId == null) return null;

        return FotMobLeaguePlayer(
          playerId: playerId,
          playerName: player['ParticipantName'] as String? ?? '',
          teamName: player['TeamName'] as String? ?? '',
          teamId: player['TeamId'] as int? ?? 0,
          value: (player['StatValue'] as num?)?.toInt() ?? 0,
        );
      }).whereType<FotMobLeaguePlayer>().toList();
    } catch (_) {
      return [];
    }
  }

  /// Get league data by FotMob league ID directly
  Future<FotMobLeagueStats?> getLeagueStatsById(int leagueId) async {
    final url = '$_baseURL/leagues?id=$leagueId';
    final data = await _fetch(url);
    if (data == null) return null;
    return FotMobLeagueStats.fromJson(data);
  }

  /// Get top scorers for a league by name
  Future<List<FotMobLeaguePlayer>> getLeagueTopScorers(String leagueName, {String? countryCode, int limit = 20}) async {
    final stats = await getLeagueStatsByName(leagueName, countryCode: countryCode);
    if (stats == null) return [];
    return stats.topScorers.take(limit).toList();
  }

  /// Get top assist providers for a league by name
  Future<List<FotMobLeaguePlayer>> getLeagueTopAssists(String leagueName, {String? countryCode, int limit = 20}) async {
    final stats = await getLeagueStatsByName(leagueName, countryCode: countryCode);
    if (stats == null) return [];
    return stats.topAssists.take(limit).toList();
  }
}

// Model classes for FotMob data

class FotMobPlayerData {
  final int id;
  final String name;
  final String? teamName;
  final int? teamId;
  final List<FotMobSeasonStats> seasonStats;
  final List<FotMobCareerTeam> careerTeams;

  FotMobPlayerData({
    required this.id,
    required this.name,
    this.teamName,
    this.teamId,
    required this.seasonStats,
    required this.careerTeams,
  });

  factory FotMobPlayerData.fromJson(Map<String, dynamic> json) {
    // Parse primary team
    final primaryTeam = json['primaryTeam'] as Map<String, dynamic>?;
    final teamName = primaryTeam?['teamName'] as String?;
    final teamId = primaryTeam?['teamId'] as int?;

    // Parse season stats from careerHistory.careerItems.senior.seasonEntries
    final careerHistory = json['careerHistory'] as Map<String, dynamic>?;
    final careerItems = careerHistory?['careerItems'] as Map<String, dynamic>?;
    final senior = careerItems?['senior'] as Map<String, dynamic>?;
    final seasonEntries = senior?['seasonEntries'] as List<dynamic>? ?? [];
    final nationalTeam = careerItems?['national team'] as Map<String, dynamic>?;
    final nationalSeasons = nationalTeam?['seasonEntries'] as List<dynamic>? ?? [];

    final seasonStats = <FotMobSeasonStats>[];

    // Add club season stats
    for (final entry in seasonEntries) {
      final e = entry as Map<String, dynamic>;
      seasonStats.add(FotMobSeasonStats.fromJson(e, isNational: false));
    }

    // Add national team season stats
    for (final entry in nationalSeasons) {
      final e = entry as Map<String, dynamic>;
      seasonStats.add(FotMobSeasonStats.fromJson(e, isNational: true));
    }

    // Parse career teams from careerHistory.careerItems.senior.teamEntries
    final teamEntries = senior?['teamEntries'] as List<dynamic>? ?? [];
    final careerTeams = teamEntries.map((e) {
      return FotMobCareerTeam.fromJson(e as Map<String, dynamic>);
    }).toList();

    return FotMobPlayerData(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      teamName: teamName,
      teamId: teamId,
      seasonStats: seasonStats,
      careerTeams: careerTeams,
    );
  }
}

class FotMobSeasonStats {
  final String seasonName;
  final String teamName;
  final int? teamId;
  final int appearances;
  final int goals;
  final int assists;
  final double? rating;
  final bool isNational;
  final List<FotMobTournamentStats> tournamentStats;

  FotMobSeasonStats({
    required this.seasonName,
    required this.teamName,
    this.teamId,
    required this.appearances,
    required this.goals,
    required this.assists,
    this.rating,
    required this.isNational,
    required this.tournamentStats,
  });

  factory FotMobSeasonStats.fromJson(Map<String, dynamic> json, {bool isNational = false}) {
    final ratingData = json['rating'] as Map<String, dynamic>?;
    double? rating;
    if (ratingData != null) {
      final r = ratingData['rating'];
      if (r is String) {
        rating = double.tryParse(r);
      } else if (r is num) {
        rating = r.toDouble();
      }
    }

    final tournamentStatsJson = json['tournamentStats'] as List<dynamic>? ?? [];
    final tournamentStats = tournamentStatsJson.map((t) {
      return FotMobTournamentStats.fromJson(t as Map<String, dynamic>);
    }).toList();

    return FotMobSeasonStats(
      seasonName: json['seasonName'] as String? ?? '',
      teamName: json['team'] as String? ?? '',
      teamId: json['teamId'] as int?,
      appearances: int.tryParse(json['appearances']?.toString() ?? '0') ?? 0,
      goals: int.tryParse(json['goals']?.toString() ?? '0') ?? 0,
      assists: int.tryParse(json['assists']?.toString() ?? '0') ?? 0,
      rating: rating,
      isNational: isNational,
      tournamentStats: tournamentStats,
    );
  }
}

class FotMobTournamentStats {
  final String leagueName;
  final int leagueId;
  final String seasonName;
  final int appearances;
  final int goals;
  final int assists;
  final double? rating;

  FotMobTournamentStats({
    required this.leagueName,
    required this.leagueId,
    required this.seasonName,
    required this.appearances,
    required this.goals,
    required this.assists,
    this.rating,
  });

  factory FotMobTournamentStats.fromJson(Map<String, dynamic> json) {
    final ratingData = json['rating'] as Map<String, dynamic>?;
    double? rating;
    if (ratingData != null) {
      final r = ratingData['rating'];
      if (r is String) {
        rating = double.tryParse(r);
      } else if (r is num) {
        rating = r.toDouble();
      }
    }

    return FotMobTournamentStats(
      leagueName: json['leagueName'] as String? ?? '',
      leagueId: json['leagueId'] as int? ?? 0,
      seasonName: json['seasonName'] as String? ?? '',
      appearances: int.tryParse(json['appearances']?.toString() ?? '0') ?? 0,
      goals: int.tryParse(json['goals']?.toString() ?? '0') ?? 0,
      assists: int.tryParse(json['assists']?.toString() ?? '0') ?? 0,
      rating: rating,
    );
  }
}

class FotMobCareerTeam {
  final String teamName;
  final int teamId;
  final int appearances;
  final int goals;
  final int assists;
  final String? startDate;
  final String? endDate;
  final bool isActive;

  FotMobCareerTeam({
    required this.teamName,
    required this.teamId,
    required this.appearances,
    required this.goals,
    required this.assists,
    this.startDate,
    this.endDate,
    required this.isActive,
  });

  factory FotMobCareerTeam.fromJson(Map<String, dynamic> json) {
    return FotMobCareerTeam(
      teamName: json['team'] as String? ?? '',
      teamId: json['teamId'] as int? ?? 0,
      appearances: int.tryParse(json['appearances']?.toString() ?? '0') ?? 0,
      goals: int.tryParse(json['goals']?.toString() ?? '0') ?? 0,
      assists: int.tryParse(json['assists']?.toString() ?? '0') ?? 0,
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      isActive: json['active'] as bool? ?? false,
    );
  }
}

class FotMobLeagueStats {
  final List<FotMobLeaguePlayer> topScorers;
  final List<FotMobLeaguePlayer> topAssists;

  FotMobLeagueStats({
    required this.topScorers,
    required this.topAssists,
  });

  factory FotMobLeagueStats.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>?;
    final players = stats?['players'] as List<dynamic>? ?? [];

    final topScorers = <FotMobLeaguePlayer>[];
    final topAssists = <FotMobLeaguePlayer>[];

    for (final category in players) {
      final cat = category as Map<String, dynamic>;
      final header = cat['header'] as String? ?? '';
      final localizedId = cat['localizedTitleId'] as String? ?? '';
      final topThree = cat['topThree'] as List<dynamic>? ?? [];

      if (header == 'Top scorer' || localizedId == 'goals_title') {
        for (final p in topThree) {
          final player = FotMobLeaguePlayer.fromJson(p as Map<String, dynamic>);
          if (player != null) topScorers.add(player);
        }
      } else if (header == 'Assists' || localizedId == 'goal_assist_title') {
        for (final p in topThree) {
          final player = FotMobLeaguePlayer.fromJson(p as Map<String, dynamic>);
          if (player != null) topAssists.add(player);
        }
      }
    }

    return FotMobLeagueStats(
      topScorers: topScorers,
      topAssists: topAssists,
    );
  }
}

class FotMobLeaguePlayer {
  final int playerId;
  final String playerName;
  final String teamName;
  final int teamId;
  final int value;

  FotMobLeaguePlayer({
    required this.playerId,
    required this.playerName,
    required this.teamName,
    required this.teamId,
    required this.value,
  });

  String get playerImageURL => 'https://images.fotmob.com/image_resources/playerimages/$playerId.png';
  String get teamLogoURL => 'https://images.fotmob.com/image_resources/logo/teamlogo/$teamId.png';

  static FotMobLeaguePlayer? fromJson(Map<String, dynamic> json) {
    final playerId = json['id'] as int?;
    if (playerId == null) return null;

    return FotMobLeaguePlayer(
      playerId: playerId,
      playerName: json['name'] as String? ?? '',
      teamName: json['teamName'] as String? ?? '',
      teamId: json['teamId'] as int? ?? 0,
      value: json['value'] as int? ?? 0,
    );
  }
}
