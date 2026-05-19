import 'dart:convert';
import 'dart:io' show Platform;
import 'package:http/http.dart' as http;
import 'package:cupertino_http/cupertino_http.dart';
import '../models/transfer.dart';

class TheSportsDBService {
  static final TheSportsDBService _instance = TheSportsDBService._();
  static TheSportsDBService get instance => _instance;

  TheSportsDBService._();

  static const String _baseURL = 'https://www.thesportsdb.com/api/v1/json/3';

  late final http.Client _client = _createClient();
  static const Duration _timeout = Duration(seconds: 15);

  static http.Client _createClient() {
    if (Platform.isIOS || Platform.isMacOS) {
      final config = URLSessionConfiguration.defaultSessionConfiguration()
        ..httpAdditionalHeaders = {
          'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
          'Accept': 'application/json',
        };
      return CupertinoClient.fromSessionConfiguration(config);
    }
    return http.Client();
  }

  Future<Map<String, dynamic>?> _fetch(String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  Future<List<PlayerSearchResult>> searchPlayers(String query) async {
    if (query.length < 3) return [];

    final url = '$_baseURL/searchplayers.php?p=${Uri.encodeComponent(query)}';
    final data = await _fetch(url);

    if (data == null) return [];

    final players = data['player'] as List<dynamic>?;
    if (players == null) return [];

    return players.map((p) {
      final player = p as Map<String, dynamic>;
      return PlayerSearchResult(
        id: player['idPlayer']?.toString() ?? '',
        name: player['strPlayer'] ?? '',
        club: player['strTeam'] ?? '',
        imageURL: player['strCutout'] ?? player['strThumb'],
        nationalityImageURL: null,
      );
    }).toList();
  }

  Future<Map<String, dynamic>?> getPlayerDetails(String playerId) async {
    final url = '$_baseURL/lookupplayer.php?id=$playerId';
    final data = await _fetch(url);

    if (data == null) return null;

    final players = data['players'] as List<dynamic>?;
    if (players == null || players.isEmpty) return null;

    return players.first as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> getPlayerHonours(String playerId) async {
    final url = '$_baseURL/lookuphonours.php?id=$playerId';
    final data = await _fetch(url);

    if (data == null) return [];

    final honours = data['honours'] as List<dynamic>?;
    if (honours == null) return [];

    return honours.cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> getPlayerCareer(String playerId) async {
    final url = '$_baseURL/lookupformerteams.php?id=$playerId';
    final data = await _fetch(url);

    if (data == null) return [];

    final teams = data['formerteams'] as List<dynamic>?;
    if (teams == null) return [];

    return teams.cast<Map<String, dynamic>>();
  }

  /// Get team images by team name (for banner/fanart)
  Future<TeamImages?> getTeamImages(String teamName) async {
    if (teamName.isEmpty) return null;

    final url = '$_baseURL/searchteams.php?t=${Uri.encodeComponent(teamName)}';
    final data = await _fetch(url);

    if (data == null) return null;

    final teams = data['teams'] as List<dynamic>?;
    if (teams == null || teams.isEmpty) return null;

    final team = teams.first as Map<String, dynamic>;
    return TeamImages(
      fanart: team['strTeamFanart1'] as String?,
      fanart2: team['strTeamFanart2'] as String?,
      fanart3: team['strTeamFanart3'] as String?,
      fanart4: team['strTeamFanart4'] as String?,
      banner: team['strBanner'] as String?,
      badge: team['strBadge'] as String?,
      logo: team['strLogo'] as String?,
      jersey: team['strTeamJersey'] as String?,
      stadium: team['strStadiumThumb'] as String?,
    );
  }

  /// Get player images by name (for fallback when ESPN headshot fails)
  Future<PlayerImages?> getPlayerImages(String playerName) async {
    if (playerName.isEmpty) return null;

    final url = '$_baseURL/searchplayers.php?p=${Uri.encodeComponent(playerName)}';
    final data = await _fetch(url);

    if (data == null) return null;

    final players = data['player'] as List<dynamic>?;
    if (players == null || players.isEmpty) return null;

    final player = players.first as Map<String, dynamic>;
    return PlayerImages(
      cutout: player['strCutout'] as String?,
      thumb: player['strThumb'] as String?,
      render: player['strRender'] as String?,
    );
  }

  /// Get league images by league ID (legacy method)
  Future<LeagueImages?> getLeagueImages(String leagueId) async {
    if (leagueId.isEmpty) return null;

    final url = '$_baseURL/lookupleague.php?id=$leagueId';
    final data = await _fetch(url);

    if (data == null) return null;

    final leagues = data['leagues'] as List<dynamic>?;
    if (leagues == null || leagues.isEmpty) return null;

    final league = leagues.first as Map<String, dynamic>;
    return _parseLeagueImages(league);
  }

  /// Search for league images dynamically by league name
  /// This searches TheSportsDB and filters to only Soccer leagues
  Future<LeagueImages?> searchLeagueImages(String leagueName) async {
    if (leagueName.isEmpty) return null;

    // Search all soccer leagues
    final url = '$_baseURL/search_all_leagues.php?s=Soccer';
    final data = await _fetch(url);

    if (data == null) return null;

    final leagues = data['countrys'] as List<dynamic>?;
    if (leagues == null || leagues.isEmpty) return null;

    // Find best match by league name (case-insensitive)
    final searchLower = leagueName.toLowerCase();
    Map<String, dynamic>? bestMatch;

    for (final l in leagues) {
      final league = l as Map<String, dynamic>;
      final name = (league['strLeague'] as String?)?.toLowerCase() ?? '';
      final altName = (league['strLeagueAlternate'] as String?)?.toLowerCase() ?? '';

      // Exact match
      if (name == searchLower || altName == searchLower) {
        bestMatch = league;
        break;
      }
      // Contains match
      if (bestMatch == null && (name.contains(searchLower) || searchLower.contains(name))) {
        bestMatch = league;
      }
    }

    if (bestMatch == null) return null;

    // Get the league ID and fetch full details
    final leagueId = bestMatch['idLeague'] as String?;
    if (leagueId == null) return null;

    return getLeagueImages(leagueId);
  }

  LeagueImages _parseLeagueImages(Map<String, dynamic> league) {
    return LeagueImages(
      fanart1: league['strFanart1'] as String?,
      fanart2: league['strFanart2'] as String?,
      fanart3: league['strFanart3'] as String?,
      fanart4: league['strFanart4'] as String?,
      banner: league['strBanner'] as String?,
      badge: league['strBadge'] as String?,
      logo: league['strLogo'] as String?,
      poster: league['strPoster'] as String?,
      trophy: league['strTrophy'] as String?,
    );
  }
}

class PlayerImages {
  final String? cutout;
  final String? thumb;
  final String? render;

  PlayerImages({this.cutout, this.thumb, this.render});

  String? get bestURL => cutout ?? thumb ?? render;
}

class TeamImages {
  final String? fanart;
  final String? fanart2;
  final String? fanart3;
  final String? fanart4;
  final String? banner;
  final String? badge;
  final String? logo;
  final String? jersey;
  final String? stadium;

  TeamImages({
    this.fanart,
    this.fanart2,
    this.fanart3,
    this.fanart4,
    this.banner,
    this.badge,
    this.logo,
    this.jersey,
    this.stadium,
  });

  static String? _nonEmpty(String? v) => (v?.isNotEmpty == true) ? v : null;

  String? get bestFanart =>
      _nonEmpty(fanart) ?? _nonEmpty(fanart2) ?? _nonEmpty(fanart3) ?? _nonEmpty(fanart4);
  String? get bestBanner => _nonEmpty(banner) ?? bestFanart;
}

class LeagueImages {
  final String? fanart1;
  final String? fanart2;
  final String? fanart3;
  final String? fanart4;
  final String? banner;
  final String? badge;
  final String? logo;
  final String? poster;
  final String? trophy;

  LeagueImages({
    this.fanart1,
    this.fanart2,
    this.fanart3,
    this.fanart4,
    this.banner,
    this.badge,
    this.logo,
    this.poster,
    this.trophy,
  });

  static String? _nonEmpty(String? v) => (v?.isNotEmpty == true) ? v : null;

  String? get bestFanart =>
      _nonEmpty(fanart1) ?? _nonEmpty(fanart2) ?? _nonEmpty(fanart3) ?? _nonEmpty(fanart4);

  String? get bestBanner => _nonEmpty(bestFanart) ?? _nonEmpty(banner) ?? _nonEmpty(poster);
}
