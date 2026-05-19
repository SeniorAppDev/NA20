import 'dart:convert';
import 'dart:io' show Platform;
import 'package:http/http.dart' as http;
import 'package:cupertino_http/cupertino_http.dart';

class SofaScoreService {
  static final SofaScoreService _instance = SofaScoreService._();
  static SofaScoreService get instance => _instance;

  SofaScoreService._();

  static const String _baseURL = 'https://api.sofascore.com/api/v1';

  // Use native iOS networking (NSURLSession) to avoid TLS fingerprint blocking
  late final http.Client _client = _createClient();
  static const Duration _timeout = Duration(seconds: 15);

  static http.Client _createClient() {
    if (Platform.isIOS || Platform.isMacOS) {
      final config = URLSessionConfiguration.defaultSessionConfiguration()
        ..httpAdditionalHeaders = {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
          'Referer': 'https://www.sofascore.com',
          'Accept': 'application/json',
        };
      return CupertinoClient.fromSessionConfiguration(config);
    }
    return http.Client();
  }

  // Known player IDs for popular players (SofaScore IDs)
  static const _knownPlayerIds = <String, int>{
    'lionel messi': 12994,
    'cristiano ronaldo': 750,
    'kylian mbappé': 847066,
    'kylian mbappe': 847066,
    'erling haaland': 839956,
    'neymar': 30392,
    'mohamed salah': 145592,
    'kevin de bruyne': 70999,
    'robert lewandowski': 36550,
    'harry kane': 89881,
    'vinicius junior': 867368,
    'jude bellingham': 955921,
    'bukayo saka': 934235,
    'marcus rashford': 847078,
    'bruno fernandes': 282212,
    'declan rice': 857072,
    'luka modric': 10785,
    'toni kroos': 36549,
    'rodri': 367121,
    'virgil van dijk': 134513,
  };

  int? getKnownPlayerId(String name) {
    return _knownPlayerIds[name.toLowerCase()];
  }

  Future<Map<String, dynamic>?> _fetch(String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>?;
      }
    } catch (_) {
    }
    return null;
  }

  /// Search for a player by name
  Future<List<PlayerSearchResult>> searchPlayer(String query) async {
    if (query.length < 3) return [];

    // Check known players first
    final knownId = getKnownPlayerId(query);
    if (knownId != null) {
      final profile = await getPlayerProfile(knownId);
      if (profile != null) {
        return [
          PlayerSearchResult(
            id: knownId,
            name: profile.name,
            teamName: profile.teamName,
            position: profile.position,
          )
        ];
      }
    }

    // Search via SofaScore API
    final url = '$_baseURL/search/players?query=${Uri.encodeComponent(query)}&page=0';
    final data = await _fetch(url);

    if (data == null) return [];

    final results = data['results'] as List<dynamic>?;
    if (results == null) return [];

    return results.take(10).map((p) {
      final player = p as Map<String, dynamic>;
      final team = player['team'] as Map<String, dynamic>?;
      return PlayerSearchResult(
        id: player['id'] as int? ?? 0,
        name: player['name'] as String? ?? '',
        teamName: team?['name'] as String? ?? '',
        position: player['position'] as String? ?? '',
      );
    }).toList().where((p) => p.id > 0).toList();
  }

  /// Get player profile
  Future<PlayerProfile?> getPlayerProfile(int playerId) async {
    final url = '$_baseURL/player/$playerId';
    final data = await _fetch(url);
    if (data == null) return null;

    final player = data['player'] as Map<String, dynamic>?;
    if (player == null) return null;

    final team = player['team'] as Map<String, dynamic>?;

    return PlayerProfile(
      id: playerId,
      name: player['name'] as String? ?? '',
      teamId: team?['id'] as int?,
      teamName: team?['name'] as String? ?? '',
      position: player['position'] as String? ?? '',
      nationality: (player['country'] as Map<String, dynamic>?)?['name'] as String?,
      nationalityCode: (player['country'] as Map<String, dynamic>?)?['alpha2'] as String?,
      height: player['height'] as int?,
      marketValue: player['proposedMarketValue'] as int?,
      contractExpiry: player['contractUntilTimestamp'] as int?,
      jerseyNumber: player['jerseyNumber'] as String?,
    );
  }

  /// Get player seasons for statistics
  Future<List<PlayerSeason>> getPlayerSeasons(int playerId) async {
    final url = '$_baseURL/player/$playerId/statistics/seasons';
    final data = await _fetch(url);

    if (data == null) return [];

    final seasons = data['uniqueTournamentSeasons'] as List<dynamic>?;
    if (seasons == null) return [];

    final result = <PlayerSeason>[];
    for (final seasonData in seasons) {
      final s = seasonData as Map<String, dynamic>;
      final tournament = s['uniqueTournament'] as Map<String, dynamic>?;
      final seasonsList = s['seasons'] as List<dynamic>?;

      if (tournament == null || seasonsList == null) continue;

      for (final season in seasonsList) {
        final ss = season as Map<String, dynamic>;
        result.add(PlayerSeason(
          tournamentId: tournament['id'] as int? ?? 0,
          tournamentName: tournament['name'] as String? ?? '',
          seasonId: ss['id'] as int? ?? 0,
          seasonName: ss['name'] as String? ?? '',
        ));
      }
    }
    return result;
  }

  /// Get season statistics for a player
  Future<SeasonStats?> getSeasonStats(int playerId, int tournamentId, int seasonId) async {
    final url = '$_baseURL/player/$playerId/unique-tournament/$tournamentId/season/$seasonId/statistics/overall';
    final data = await _fetch(url);

    if (data == null) return null;

    final stats = data['statistics'] as Map<String, dynamic>?;
    if (stats == null) return null;

    return SeasonStats(
      appearances: stats['appearances'] as int? ?? 0,
      goals: stats['goals'] as int? ?? 0,
      assists: stats['assists'] as int? ?? 0,
      minutesPlayed: stats['minutesPlayed'] as int? ?? 0,
      rating: (stats['rating'] as num?)?.toDouble(),
      yellowCards: stats['yellowCards'] as int? ?? 0,
      redCards: stats['redCards'] as int? ?? 0,
      shotsTotal: stats['totalShots'] as int?,
      shotsOnTarget: stats['shotsOnTarget'] as int?,
      passAccuracy: (stats['accuratePassesPercentage'] as num?)?.toDouble(),
      duelsWon: stats['groundDuelsWon'] as int?,
      duelsTotal: stats['groundDuelsWonPercentage'] != null
          ? ((stats['groundDuelsWon'] as int? ?? 0) * 100 /
                  (stats['groundDuelsWonPercentage'] as num))
              .round()
          : null,
      aerialWon: stats['aerialDuelsWon'] as int?,
      aerialTotal: stats['aerialDuelsWonPercentage'] != null
          ? ((stats['aerialDuelsWon'] as int? ?? 0) * 100 /
                  (stats['aerialDuelsWonPercentage'] as num))
              .round()
          : null,
      tackles: stats['tackles'] as int?,
      interceptions: stats['interceptions'] as int?,
      cleanSheets: stats['cleanSheet'] as int?,
    );
  }

  Future<Map<String, dynamic>?> getPlayerDetails(String playerId) async {
    final url = '$_baseURL/player/$playerId';
    return _fetch(url);
  }

  Future<List<Map<String, dynamic>>> getPlayerStatistics(String playerId) async {
    final url = '$_baseURL/player/$playerId/statistics/seasons';
    final data = await _fetch(url);

    if (data == null) return [];

    final seasons = data['uniqueTournamentSeasons'] as List<dynamic>?;
    if (seasons == null) return [];

    return seasons.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>?> getPlayerSeasonStats(
    String playerId,
    String tournamentId,
    String seasonId,
  ) async {
    final url = '$_baseURL/player/$playerId/unique-tournament/$tournamentId/season/$seasonId/statistics/overall';
    return _fetch(url);
  }

  Future<List<Map<String, dynamic>>> getPlayerTransferHistory(String playerId) async {
    final url = '$_baseURL/player/$playerId/transfer-history';
    final data = await _fetch(url);

    if (data == null) return [];

    final transfers = data['transferHistory'] as List<dynamic>?;
    if (transfers == null) return [];

    return transfers.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>?> getMatchDetails(String matchId) async {
    final url = '$_baseURL/event/$matchId';
    return _fetch(url);
  }

  /// Search for a match by team names and date to get SofaScore event ID
  Future<int?> searchMatch(String homeTeam, String awayTeam, DateTime date) async {
    // Format date for search
    final dateStr = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    final normalizedHome = _normalizeTeamName(homeTeam);
    final normalizedAway = _normalizeTeamName(awayTeam);

    // Strategy 1: Try scheduled events endpoint for that date
    final url = '$_baseURL/sport/football/scheduled-events/$dateStr';
    final data = await _fetch(url);

    if (data != null) {
      final events = data['events'] as List<dynamic>?;
      if (events != null) {
        for (final event in events) {
          final eventId = _matchEventToTeams(event as Map<String, dynamic>, normalizedHome, normalizedAway, date);
          if (eventId != null) return eventId;
        }
      }
    }

    // Strategy 2: Search by team name and get their events
    final teamId = await _searchTeamId(homeTeam);
    if (teamId != null) {
      // Try team's last events (for finished matches)
      final lastUrl = '$_baseURL/team/$teamId/events/last/0';
      final lastData = await _fetch(lastUrl);
      if (lastData != null) {
        final lastEvents = lastData['events'] as List<dynamic>?;
        if (lastEvents != null) {
          for (final event in lastEvents) {
            final eventId = _matchEventToTeams(event as Map<String, dynamic>, normalizedHome, normalizedAway, date);
            if (eventId != null) return eventId;
          }
        }
      }

      // Try team's next events (for upcoming matches)
      final nextUrl = '$_baseURL/team/$teamId/events/next/0';
      final nextData = await _fetch(nextUrl);
      if (nextData != null) {
        final nextEvents = nextData['events'] as List<dynamic>?;
        if (nextEvents != null) {
          for (final event in nextEvents) {
            final eventId = _matchEventToTeams(event as Map<String, dynamic>, normalizedHome, normalizedAway, date);
            if (eventId != null) return eventId;
          }
        }
      }
    }

    return null;
  }

  Future<int?> _searchTeamId(String teamName) async {
    final normalized = _normalizeTeamName(teamName);
    final encoded = Uri.encodeComponent(normalized);

    final url = '$_baseURL/search/all?q=$encoded';
    final data = await _fetch(url);
    if (data == null) return null;

    final teams = data['teams'] as List<dynamic>?;
    if (teams == null || teams.isEmpty) return null;

    for (final team in teams) {
      final t = team as Map<String, dynamic>;
      final name = _normalizeTeamName(t['name'] as String? ?? '');
      final shortName = _normalizeTeamName(t['shortName'] as String? ?? '');
      if (_fuzzyMatch(normalized, name) || _fuzzyMatch(normalized, shortName)) {
        return t['id'] as int?;
      }
    }
    return teams.first is Map<String, dynamic> ? (teams.first as Map<String, dynamic>)['id'] as int? : null;
  }

  int? _matchEventToTeams(Map<String, dynamic> event, String normalizedHome, String normalizedAway, DateTime date) {
    final home = event['homeTeam'] as Map<String, dynamic>?;
    final away = event['awayTeam'] as Map<String, dynamic>?;

    if (home == null || away == null) return null;

    final homeName = _normalizeTeamName(home['name'] as String? ?? '');
    final homeShort = _normalizeTeamName(home['shortName'] as String? ?? '');
    final awayName = _normalizeTeamName(away['name'] as String? ?? '');
    final awayShort = _normalizeTeamName(away['shortName'] as String? ?? '');

    final homeMatches = _fuzzyMatch(normalizedHome, homeName) || _fuzzyMatch(normalizedHome, homeShort);
    final awayMatches = _fuzzyMatch(normalizedAway, awayName) || _fuzzyMatch(normalizedAway, awayShort);

    if (homeMatches && awayMatches) {
      // Check date matches (within 48 hours tolerance for timezone differences)
      final timestamp = event['startTimestamp'] as int?;
      if (timestamp != null) {
        final eventDate = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
        final diff = eventDate.difference(date).inHours.abs();
        if (diff < 48) {
          return event['id'] as int?;
        }
      } else {
        // No timestamp, just return the match
        return event['id'] as int?;
      }
    }
    return null;
  }

  String _normalizeTeamName(String name) {
    var normalized = name.toLowerCase();
    final removals = ['fc ', ' fc', 'cf ', ' cf', 'afc ', ' afc', 'f.c.', 'a.c.', 's.c.', 'sc ', ' sc'];
    for (final removal in removals) {
      normalized = normalized.replaceAll(removal, '');
    }
    final mappings = {
      'man utd': 'manchester united',
      'man city': 'manchester city',
      'spurs': 'tottenham',
      'wolves': 'wolverhampton',
      'atleti': 'atletico madrid',
      'bayern munich': 'bayern',
      'barca': 'barcelona',
      'inter milan': 'inter',
      'ac milan': 'milan',
      'psg': 'paris saint-germain',
    };
    for (final entry in mappings.entries) {
      if (normalized.contains(entry.key)) {
        normalized = normalized.replaceAll(entry.key, entry.value);
      }
    }
    return normalized.trim();
  }

  bool _fuzzyMatch(String name1, String name2) {
    if (name1.isEmpty || name2.isEmpty) return false;
    if (name1 == name2) return true;
    if (name1.contains(name2) || name2.contains(name1)) return true;
    final words1 = name1.split(' ').toSet();
    final words2 = name2.split(' ').toSet();
    final common = words1.intersection(words2);
    return common.any((w) => w.length > 3);
  }

  /// Get full match statistics from SofaScore
  Future<MatchStats?> getMatchStatisticsParsed(int eventId) async {
    final url = '$_baseURL/event/$eventId/statistics';
    final data = await _fetch(url);

    if (data == null) return null;

    final statistics = data['statistics'] as List<dynamic>?;
    if (statistics == null) return null;

    // Parse statistics - they come in groups (All, 1st Half, 2nd Half)
    final allStats = <String, Map<String, dynamic>>{};

    for (final stat in statistics) {
      final s = stat as Map<String, dynamic>;
      final period = (s['period'] as String?)?.toLowerCase();
      if (period == 'all') {
        final groups = s['groups'] as List<dynamic>?;
        if (groups != null) {
          for (final group in groups) {
            final g = group as Map<String, dynamic>;
            final items = g['statisticsItems'] as List<dynamic>?;
            if (items != null) {
              for (final item in items) {
                final i = item as Map<String, dynamic>;
                final name = (i['name'] as String?)?.toLowerCase();
                if (name != null) {
                  allStats[name] = i;
                }
              }
            }
          }
        }
        break;
      }
    }

    // If no "All" period found, use first available
    if (allStats.isEmpty && statistics.isNotEmpty) {
      final first = statistics.first as Map<String, dynamic>;
      final groups = first['groups'] as List<dynamic>?;
      if (groups != null) {
        for (final group in groups) {
          final g = group as Map<String, dynamic>;
          final items = g['statisticsItems'] as List<dynamic>?;
          if (items != null) {
            for (final item in items) {
              final i = item as Map<String, dynamic>;
              final name = (i['name'] as String?)?.toLowerCase();
              if (name != null) {
                allStats[name] = i;
              }
            }
          }
        }
      }
    }

    return MatchStats(
      possession: _extractStatPair(allStats, 'ball possession'),
      expectedGoals: _extractStatPairDouble(allStats, 'expected goals'),
      totalShots: _extractStatPair(allStats, 'total shots'),
      shotsOnTarget: _extractStatPair(allStats, 'shots on target'),
      shotsOffTarget: _extractStatPair(allStats, 'shots off target'),
      blockedShots: _extractStatPair(allStats, 'blocked shots'),
      cornerKicks: _extractStatPair(allStats, 'corner kicks'),
      offsides: _extractStatPair(allStats, 'offsides'),
      fouls: _extractStatPair(allStats, 'fouls'),
      yellowCards: _extractStatPair(allStats, 'yellow cards'),
      redCards: _extractStatPair(allStats, 'red cards'),
      saves: _extractStatPair(allStats, 'goalkeeper saves'),
      passes: _extractStatPair(allStats, 'passes'),
      passAccuracy: _extractStatPair(allStats, 'accurate passes'),
      tackles: _extractStatPair(allStats, 'tackles'),
      interceptions: _extractStatPair(allStats, 'interceptions'),
      clearances: _extractStatPair(allStats, 'clearances'),
      bigChances: _extractStatPair(allStats, 'big chances'),
      longBalls: _extractStatPair(allStats, 'long balls'),
      crosses: _extractStatPair(allStats, 'crosses'),
      freeKicks: _extractStatPair(allStats, 'free kicks'),
      throwIns: _extractStatPair(allStats, 'throw-ins') ?? _extractStatPair(allStats, 'throw ins'),
      goalKicks: _extractStatPair(allStats, 'goal kicks'),
      bigChancesMissed: _extractStatPair(allStats, 'big chances missed'),
      dribbles: _extractStatPair(allStats, 'dribbles') ?? _extractStatPair(allStats, 'successful dribbles'),
      touches: _extractStatPair(allStats, 'touches') ?? _extractStatPair(allStats, 'touches in opposition box'),
      aerialDuelsWon: _extractStatPair(allStats, 'aerial duels won'),
      groundDuelsWon: _extractStatPair(allStats, 'ground duels won'),
    );
  }

  ({int home, int away})? _extractStatPair(Map<String, Map<String, dynamic>> stats, String key) {
    final item = stats[key];
    if (item == null) return null;
    // Prefer homeValue/awayValue numeric fields, fall back to parsing home/away strings
    final home = (item['homeValue'] as num?)?.toInt()
        ?? (item['home'] is int ? item['home'] as int : int.tryParse(item['home']?.toString().replaceAll('%', '') ?? '') ?? 0);
    final away = (item['awayValue'] as num?)?.toInt()
        ?? (item['away'] is int ? item['away'] as int : int.tryParse(item['away']?.toString().replaceAll('%', '') ?? '') ?? 0);
    return (home: home, away: away);
  }

  ({double home, double away})? _extractStatPairDouble(Map<String, Map<String, dynamic>> stats, String key) {
    final item = stats[key];
    if (item == null) return null;
    // Prefer homeValue/awayValue numeric fields, fall back to parsing home/away strings
    final home = (item['homeValue'] as num?)?.toDouble()
        ?? (item['home'] is num ? (item['home'] as num).toDouble() : double.tryParse(item['home']?.toString().replaceAll('%', '') ?? '') ?? 0);
    final away = (item['awayValue'] as num?)?.toDouble()
        ?? (item['away'] is num ? (item['away'] as num).toDouble() : double.tryParse(item['away']?.toString().replaceAll('%', '') ?? '') ?? 0);
    return (home: home, away: away);
  }

  /// Get momentum/pressure graph for a match
  Future<List<MomentumPoint>> getMomentumGraph(int eventId) async {
    final url = '$_baseURL/event/$eventId/graph';
    final data = await _fetch(url);

    if (data == null) return [];

    final points = data['graphPoints'] as List<dynamic>?;
    if (points == null) return [];

    return points.map((p) {
      final point = p as Map<String, dynamic>;
      return MomentumPoint(
        minute: (point['minute'] as num?)?.toInt() ?? 0,
        value: (point['value'] as num?)?.toInt() ?? 0,
      );
    }).toList();
  }

  /// Get shot map data for a match
  Future<List<Shot>> getShotMap(int eventId) async {
    final url = '$_baseURL/event/$eventId/shotmap';
    final data = await _fetch(url);

    if (data == null) return [];

    final shotmap = data['shotmap'] as List<dynamic>?;
    if (shotmap == null) return [];

    return shotmap.map((s) {
      final shot = s as Map<String, dynamic>;
      final player = shot['player'] as Map<String, dynamic>?;
      final coords = shot['playerCoordinates'] as Map<String, dynamic>?;

      String shotType = 'miss';
      if (shot['goalType'] != null && (shot['goalType'] as String).isNotEmpty) {
        shotType = 'goal';
      } else if (shot['shotType'] != null) {
        shotType = (shot['shotType'] as String).toLowerCase();
      } else if (shot['isGoal'] == true) {
        shotType = 'goal';
      }

      return Shot(
        id: '${eventId}-${player?['id'] ?? 0}-${shot['time'] ?? 0}',
        playerId: (player?['id'] as num?)?.toInt() ?? 0,
        playerName: player?['name'] as String? ?? player?['shortName'] as String? ?? '',
        minute: (shot['time'] as num?)?.toInt() ?? (shot['minute'] as num?)?.toInt() ?? 0,
        x: (coords?['x'] as num?)?.toDouble() ?? 0,
        y: (coords?['y'] as num?)?.toDouble() ?? 0,
        xG: (shot['xg'] as num?)?.toDouble() ?? (shot['expectedGoals'] as num?)?.toDouble(),
        shotType: shotType,
        bodyPart: shot['bodyPart'] as String?,
        situation: shot['situation'] as String?,
        isHome: shot['isHome'] as bool? ?? true,
      );
    }).toList();
  }

  /// Get match incidents (goals, cards, substitutions)
  Future<List<MatchIncident>> getMatchIncidentsParsed(int eventId) async {
    final url = '$_baseURL/event/$eventId/incidents';
    final data = await _fetch(url);

    if (data == null) return [];

    final incidents = data['incidents'] as List<dynamic>?;
    if (incidents == null) return [];

    final results = <MatchIncident>[];
    var index = 0;

    for (final incident in incidents) {
      final i = incident as Map<String, dynamic>;
      final minute = (i['time'] as num?)?.toInt() ?? (i['minute'] as num?)?.toInt() ?? 0;
      final addedTime = (i['addedTime'] as num?)?.toInt();

      final typeStr = (i['incidentType'] as String? ?? i['type'] as String? ?? '').toLowerCase();
      final incidentClass = (i['incidentClass'] as String? ?? '').toLowerCase();

      IncidentType type;
      if (typeStr.contains('goal') || incidentClass.contains('goal')) {
        if (typeStr.contains('own') || incidentClass.contains('owngoal')) {
          type = IncidentType.ownGoal;
        } else if (typeStr.contains('penalty') || incidentClass.contains('penalty')) {
          type = IncidentType.penalty;
        } else {
          type = IncidentType.goal;
        }
      } else if (typeStr.contains('penalty') && typeStr.contains('miss')) {
        type = IncidentType.missedPenalty;
      } else if (typeStr.contains('card') || incidentClass.contains('card')) {
        if (typeStr.contains('red') || incidentClass.contains('red')) {
          type = IncidentType.redCard;
        } else if (typeStr.contains('yellowred') || incidentClass.contains('yellowred')) {
          type = IncidentType.secondYellow;
        } else {
          type = IncidentType.yellowCard;
        }
      } else if (typeStr.contains('substitution') || incidentClass.contains('substitution')) {
        type = IncidentType.substitution;
      } else if (typeStr.contains('var')) {
        type = IncidentType.varDecision;
      } else if (typeStr.contains('injury')) {
        type = IncidentType.injury;
      } else if (typeStr.contains('period') && typeStr.contains('start')) {
        type = IncidentType.periodStart;
      } else if (typeStr.contains('period') && typeStr.contains('end')) {
        type = IncidentType.periodEnd;
      } else {
        type = IncidentType.unknown;
      }

      int? playerId;
      String? playerName;
      int? assistId;
      String? assistName;

      if (type == IncidentType.substitution) {
        final playerIn = i['playerIn'] as Map<String, dynamic>? ?? i['player'] as Map<String, dynamic>?;
        final playerOut = i['playerOut'] as Map<String, dynamic>? ?? i['assist1'] as Map<String, dynamic>?;
        playerId = (playerIn?['id'] as num?)?.toInt();
        playerName = playerIn?['name'] as String? ?? playerIn?['shortName'] as String?;
        assistId = (playerOut?['id'] as num?)?.toInt();
        assistName = playerOut?['name'] as String? ?? playerOut?['shortName'] as String?;
      } else {
        final player = i['player'] as Map<String, dynamic>?;
        playerId = (player?['id'] as num?)?.toInt();
        playerName = player?['name'] as String? ?? player?['shortName'] as String?;
        final assist = i['assist1'] as Map<String, dynamic>? ?? i['assist'] as Map<String, dynamic>?;
        assistId = (assist?['id'] as num?)?.toInt();
        assistName = assist?['name'] as String? ?? assist?['shortName'] as String?;
      }

      ({int home, int away})? score;
      if (i['homeScore'] != null && i['awayScore'] != null) {
        score = (home: (i['homeScore'] as num).toInt(), away: (i['awayScore'] as num).toInt());
      }

      results.add(MatchIncident(
        id: '$eventId-$index',
        minute: minute,
        addedTime: addedTime,
        type: type,
        isHome: i['isHome'] as bool? ?? true,
        playerName: playerName,
        playerId: playerId,
        assistName: assistName,
        assistId: assistId,
        description: i['description'] as String?,
        score: score,
      ));

      index++;
    }

    return results;
  }

  /// Get detailed lineups with player ratings
  Future<MatchLineups?> getMatchLineupsParsed(int eventId) async {
    final url = '$_baseURL/event/$eventId/lineups';
    final data = await _fetch(url);

    if (data == null) return null;

    final home = data['home'] as Map<String, dynamic>?;
    final away = data['away'] as Map<String, dynamic>?;

    if (home == null || away == null) return null;

    return MatchLineups(
      home: _parseTeamLineup(home),
      away: _parseTeamLineup(away),
    );
  }

  TeamLineupData _parseTeamLineup(Map<String, dynamic> data) {
    final formation = data['formation'] as String? ?? '';
    final playersData = data['players'] as List<dynamic>? ?? [];

    final starters = <LineupPlayer>[];
    final subs = <LineupPlayer>[];

    for (final playerEntry in playersData) {
      final pe = playerEntry as Map<String, dynamic>;
      final player = pe['player'] as Map<String, dynamic>?;
      if (player == null) continue;

      final playerId = (player['id'] as num?)?.toInt();
      if (playerId == null) continue;

      final stats = pe['statistics'] as Map<String, dynamic>? ?? {};

      // Parse rating safely - can be int or double from JSON
      double? rating;
      final ratingRaw = stats['rating'] ?? pe['rating'];
      if (ratingRaw is num && ratingRaw > 0) {
        rating = ratingRaw.toDouble();
      }

      final lineupPlayer = LineupPlayer(
        id: playerId,
        name: player['name'] as String? ?? player['shortName'] as String? ?? '',
        shirtNumber: (pe['shirtNumber'] as num?)?.toInt() ?? (player['jerseyNumber'] as num?)?.toInt() ?? 0,
        position: pe['position'] as String? ?? player['position'] as String? ?? '',
        rating: rating,
        isSubstituted: pe['substitute'] as bool? ?? false,
        substituteMinute: (pe['substituteMinute'] as num?)?.toInt(),
        goals: (stats['goals'] as num?)?.toInt() ?? 0,
        assists: (stats['goalAssist'] as num?)?.toInt() ?? (stats['assists'] as num?)?.toInt() ?? 0,
        yellowCards: (stats['yellowCards'] as num?)?.toInt() ?? 0,
        redCard: ((stats['redCards'] as num?)?.toInt() ?? 0) > 0,
        photoURL: 'https://api.sofascore.app/api/v1/player/$playerId/image',
      );

      if (pe['substitute'] == true) {
        subs.add(lineupPlayer);
      } else {
        starters.add(lineupPlayer);
      }
    }

    final coachData = data['coach'] as Map<String, dynamic>? ?? data['manager'] as Map<String, dynamic>?;

    return TeamLineupData(
      formation: formation,
      players: starters,
      substitutes: subs,
      coach: coachData?['name'] as String? ?? coachData?['shortName'] as String?,
      coachId: (coachData?['id'] as num?)?.toInt(),
    );
  }

  Future<Map<String, dynamic>?> getMatchStatistics(String matchId) async {
    final url = '$_baseURL/event/$matchId/statistics';
    return _fetch(url);
  }

  Future<Map<String, dynamic>?> getMatchLineups(String matchId) async {
    final url = '$_baseURL/event/$matchId/lineups';
    return _fetch(url);
  }

  Future<List<Map<String, dynamic>>> getMatchIncidents(String matchId) async {
    final url = '$_baseURL/event/$matchId/incidents';
    final data = await _fetch(url);

    if (data == null) return [];

    final incidents = data['incidents'] as List<dynamic>?;
    if (incidents == null) return [];

    return incidents.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>?> getTeamDetails(String teamId) async {
    final url = '$_baseURL/team/$teamId';
    return _fetch(url);
  }

  Future<List<Map<String, dynamic>>> getTeamPlayers(String teamId) async {
    final url = '$_baseURL/team/$teamId/players';
    final data = await _fetch(url);

    if (data == null) return [];

    final players = data['players'] as List<dynamic>?;
    if (players == null) return [];

    return players.cast<Map<String, dynamic>>();
  }

  // MARK: - League Top Players

  /// ESPN league code to SofaScore tournament ID mapping
  static const _sofascoreTournamentIds = <String, int>{
    // England
    'eng.1': 17,      // Premier League
    'eng.2': 18,      // Championship
    'eng.3': 19,      // League One
    'eng.4': 20,      // League Two
    'eng.fa': 29,     // FA Cup
    'eng.league_cup': 21, // EFL Cup
    // Spain
    'esp.1': 8,       // La Liga
    'esp.2': 547,     // La Liga 2
    'esp.copa_del_rey': 329, // Copa del Rey
    // Germany
    'ger.1': 35,      // Bundesliga
    'ger.2': 44,      // 2. Bundesliga
    'ger.dfb_pokal': 81, // DFB Pokal
    // Italy
    'ita.1': 23,      // Serie A
    'ita.2': 53,      // Serie B
    'ita.coppa_italia': 328, // Coppa Italia
    // France
    'fra.1': 34,      // Ligue 1
    'fra.2': 182,     // Ligue 2
    'fra.coupe_de_france': 335, // Coupe de France
    // Portugal
    'por.1': 238,     // Primeira Liga
    // Netherlands
    'ned.1': 37,      // Eredivisie
    // Belgium
    'bel.1': 38,      // Pro League
    // Turkey
    'tur.1': 52,      // Super Lig
    // Scotland
    'sco.1': 36,      // Premiership
    // Argentina
    'arg.1': 155,     // Liga Profesional
    // Brazil
    'bra.1': 325,     // Brasileirao Serie A
    // Mexico
    'mex.1': 352,     // Liga MX
    // USA
    'usa.1': 242,     // MLS
    // UEFA
    'uefa.champions': 7,     // Champions League
    'uefa.europa': 679,      // Europa League
    'uefa.europa.conf': 17015, // Conference League
  };

  /// Get current season ID for a tournament
  Future<int?> _getCurrentSeasonId(int tournamentId) async {
    final url = '$_baseURL/unique-tournament/$tournamentId/seasons';
    final data = await _fetch(url);
    if (data == null) return null;

    final seasons = data['seasons'] as List<dynamic>?;
    if (seasons == null || seasons.isEmpty) return null;

    final first = seasons.first as Map<String, dynamic>;
    return first['id'] as int?;
  }

  /// Fetch top scorers for a league
  Future<List<LeagueTopPlayer>> getLeagueTopScorers(String espnLeagueCode, {int limit = 20}) async {
    final tournamentId = _sofascoreTournamentIds[espnLeagueCode];
    if (tournamentId == null) return [];

    final seasonId = await _getCurrentSeasonId(tournamentId);
    if (seasonId == null) return [];

    final url = '$_baseURL/unique-tournament/$tournamentId/season/$seasonId/statistics?limit=$limit&order=-goals&accumulation=total&group=summary';
    final data = await _fetch(url);
    if (data == null) return [];

    return _parseTopPlayers(data, 'goals');
  }

  /// Fetch top assist providers for a league
  Future<List<LeagueTopPlayer>> getLeagueTopAssists(String espnLeagueCode, {int limit = 20}) async {
    final tournamentId = _sofascoreTournamentIds[espnLeagueCode];
    if (tournamentId == null) return [];

    final seasonId = await _getCurrentSeasonId(tournamentId);
    if (seasonId == null) return [];

    final url = '$_baseURL/unique-tournament/$tournamentId/season/$seasonId/statistics?limit=$limit&order=-assists&accumulation=total&group=summary';
    final data = await _fetch(url);
    if (data == null) return [];

    return _parseTopPlayers(data, 'assists');
  }

  List<LeagueTopPlayer> _parseTopPlayers(Map<String, dynamic> json, String statKey) {
    final results = json['results'] as List<dynamic>?;
    if (results == null) return [];

    return results.map((entry) {
      final e = entry as Map<String, dynamic>;
      final player = e['player'] as Map<String, dynamic>?;
      if (player == null) return null;

      final playerId = player['id'] as int?;
      if (playerId == null) return null;

      final playerName = player['name'] as String? ?? '';
      final team = e['team'] as Map<String, dynamic>? ?? player['team'] as Map<String, dynamic>? ?? {};
      final teamName = team['name'] as String? ?? '';
      final teamId = team['id'] as int?;

      // Get stat value
      int value = 0;
      if (e[statKey] is int) {
        value = e[statKey] as int;
      } else if (e['statistics'] is Map<String, dynamic>) {
        final stats = e['statistics'] as Map<String, dynamic>;
        value = stats[statKey] as int? ?? 0;
      }

      return LeagueTopPlayer(
        playerId: playerId,
        playerName: playerName,
        playerImageURL: 'https://api.sofascore.app/api/v1/player/$playerId/image',
        teamName: teamName,
        teamLogoURL: teamId != null ? 'https://api.sofascore.app/api/v1/team/$teamId/image' : null,
        value: value,
      );
    }).whereType<LeagueTopPlayer>().toList();
  }
}

// Model classes for SofaScore data

class PlayerSearchResult {
  final int id;
  final String name;
  final String teamName;
  final String position;

  PlayerSearchResult({
    required this.id,
    required this.name,
    required this.teamName,
    required this.position,
  });
}

class PlayerProfile {
  final int id;
  final String name;
  final int? teamId;
  final String teamName;
  final String position;
  final String? nationality;
  final String? nationalityCode;
  final int? height;
  final int? marketValue;
  final int? contractExpiry;
  final String? jerseyNumber;

  PlayerProfile({
    required this.id,
    required this.name,
    this.teamId,
    required this.teamName,
    required this.position,
    this.nationality,
    this.nationalityCode,
    this.height,
    this.marketValue,
    this.contractExpiry,
    this.jerseyNumber,
  });
}

class PlayerSeason {
  final int tournamentId;
  final String tournamentName;
  final int seasonId;
  final String seasonName;

  PlayerSeason({
    required this.tournamentId,
    required this.tournamentName,
    required this.seasonId,
    required this.seasonName,
  });
}

class SeasonStats {
  final int appearances;
  final int goals;
  final int assists;
  final int minutesPlayed;
  final double? rating;
  final int yellowCards;
  final int redCards;
  final int? shotsTotal;
  final int? shotsOnTarget;
  final double? passAccuracy;
  final int? duelsWon;
  final int? duelsTotal;
  final int? aerialWon;
  final int? aerialTotal;
  final int? tackles;
  final int? interceptions;
  final int? cleanSheets;

  SeasonStats({
    required this.appearances,
    required this.goals,
    required this.assists,
    required this.minutesPlayed,
    this.rating,
    required this.yellowCards,
    required this.redCards,
    this.shotsTotal,
    this.shotsOnTarget,
    this.passAccuracy,
    this.duelsWon,
    this.duelsTotal,
    this.aerialWon,
    this.aerialTotal,
    this.tackles,
    this.interceptions,
    this.cleanSheets,
  });
}

class LeagueTopPlayer {
  final int playerId;
  final String playerName;
  final String playerImageURL;
  final String teamName;
  final String? teamLogoURL;
  final int value;

  LeagueTopPlayer({
    required this.playerId,
    required this.playerName,
    required this.playerImageURL,
    required this.teamName,
    this.teamLogoURL,
    required this.value,
  });
}

// Match Statistics Models

class MatchStats {
  final ({int home, int away})? possession;
  final ({double home, double away})? expectedGoals;
  final ({int home, int away})? totalShots;
  final ({int home, int away})? shotsOnTarget;
  final ({int home, int away})? shotsOffTarget;
  final ({int home, int away})? blockedShots;
  final ({int home, int away})? cornerKicks;
  final ({int home, int away})? offsides;
  final ({int home, int away})? fouls;
  final ({int home, int away})? yellowCards;
  final ({int home, int away})? redCards;
  final ({int home, int away})? saves;
  final ({int home, int away})? passes;
  final ({int home, int away})? passAccuracy;
  final ({int home, int away})? tackles;
  final ({int home, int away})? interceptions;
  final ({int home, int away})? clearances;
  final ({int home, int away})? bigChances;
  final ({int home, int away})? longBalls;
  final ({int home, int away})? crosses;
  final ({int home, int away})? freeKicks;
  final ({int home, int away})? throwIns;
  final ({int home, int away})? goalKicks;
  final ({int home, int away})? bigChancesMissed;
  final ({int home, int away})? dribbles;
  final ({int home, int away})? touches;
  final ({int home, int away})? aerialDuelsWon;
  final ({int home, int away})? groundDuelsWon;

  MatchStats({
    this.possession,
    this.expectedGoals,
    this.totalShots,
    this.shotsOnTarget,
    this.shotsOffTarget,
    this.blockedShots,
    this.cornerKicks,
    this.offsides,
    this.fouls,
    this.yellowCards,
    this.redCards,
    this.saves,
    this.passes,
    this.passAccuracy,
    this.tackles,
    this.interceptions,
    this.clearances,
    this.bigChances,
    this.longBalls,
    this.crosses,
    this.freeKicks,
    this.throwIns,
    this.goalKicks,
    this.bigChancesMissed,
    this.dribbles,
    this.touches,
    this.aerialDuelsWon,
    this.groundDuelsWon,
  });
}

class MomentumPoint {
  final int minute;
  final int value; // -100 to 100

  MomentumPoint({required this.minute, required this.value});
}

class Shot {
  final String id;
  final int playerId;
  final String playerName;
  final int minute;
  final double x; // 0-100
  final double y; // 0-100
  final double? xG;
  final String shotType; // goal, saved, blocked, miss
  final String? bodyPart;
  final String? situation;
  final bool isHome;

  Shot({
    required this.id,
    required this.playerId,
    required this.playerName,
    required this.minute,
    required this.x,
    required this.y,
    this.xG,
    required this.shotType,
    this.bodyPart,
    this.situation,
    required this.isHome,
  });
}

enum IncidentType {
  goal,
  ownGoal,
  penalty,
  missedPenalty,
  yellowCard,
  redCard,
  secondYellow,
  substitution,
  varDecision,
  injury,
  periodStart,
  periodEnd,
  unknown,
}

class MatchIncident {
  final String id;
  final int minute;
  final int? addedTime;
  final IncidentType type;
  final bool isHome;
  final String? playerName;
  final int? playerId;
  final String? assistName;
  final int? assistId;
  final String? description;
  final ({int home, int away})? score;

  MatchIncident({
    required this.id,
    required this.minute,
    this.addedTime,
    required this.type,
    required this.isHome,
    this.playerName,
    this.playerId,
    this.assistName,
    this.assistId,
    this.description,
    this.score,
  });
}

class MatchLineups {
  final TeamLineupData home;
  final TeamLineupData away;

  MatchLineups({required this.home, required this.away});
}

class TeamLineupData {
  final String formation;
  final List<LineupPlayer> players;
  final List<LineupPlayer> substitutes;
  final String? coach;
  final int? coachId;

  TeamLineupData({
    required this.formation,
    required this.players,
    required this.substitutes,
    this.coach,
    this.coachId,
  });
}

class LineupPlayer {
  final int id;
  final String name;
  final int shirtNumber;
  final String position;
  final double? rating;
  final bool isSubstituted;
  final int? substituteMinute;
  final int goals;
  final int assists;
  final int yellowCards;
  final bool redCard;
  final String photoURL;

  LineupPlayer({
    required this.id,
    required this.name,
    required this.shirtNumber,
    required this.position,
    this.rating,
    required this.isSubstituted,
    this.substituteMinute,
    required this.goals,
    required this.assists,
    required this.yellowCards,
    required this.redCard,
    required this.photoURL,
  });
}
