enum GameStatus {
  scheduled,
  inProgress,
  halftime,
  finalResult,
  postponed,
  unknown;

  factory GameStatus.fromTypeId(String typeId) {
    switch (typeId) {
      case '1':
        return GameStatus.scheduled;
      case '2':
      case '21':
      case '24':
      case '25':
      case '26':
        return GameStatus.inProgress;
      case '3':
      case '28':
        return GameStatus.finalResult;
      case '4':
      case '5':
      case '6':
        return GameStatus.postponed;
      case '22':
      case '23':
        return GameStatus.halftime;
      default:
        return GameStatus.unknown;
    }
  }

  factory GameStatus.fromState(String state) {
    switch (state) {
      case 'pre':
        return GameStatus.scheduled;
      case 'in':
        return GameStatus.inProgress;
      case 'post':
        return GameStatus.finalResult;
      default:
        return GameStatus.unknown;
    }
  }

  factory GameStatus.fromAPISports(String short) {
    switch (short) {
      case 'NS':
      case 'TBD':
        return GameStatus.scheduled;
      case '1H':
      case '2H':
      case 'ET':
      case 'BT':
      case 'P':
      case 'LIVE':
      case 'Q1':
      case 'Q2':
      case 'Q3':
      case 'Q4':
      case 'OT':
      case 'IN1':
      case 'IN2':
        return GameStatus.inProgress;
      case 'HT':
        return GameStatus.halftime;
      case 'FT':
      case 'AET':
      case 'PEN':
      case 'AOT':
        return GameStatus.finalResult;
      case 'PST':
      case 'SUSP':
      case 'INT':
      case 'ABD':
      case 'CANC':
      case 'AWD':
      case 'WO':
      case 'POST':
        return GameStatus.postponed;
      default:
        return GameStatus.unknown;
    }
  }
}

class GameTeam {
  final String id;
  final String name;
  final String abbreviation;
  final String? logoURL;
  final String? score;
  final bool isWinner;

  const GameTeam({
    required this.id,
    required this.name,
    required this.abbreviation,
    this.logoURL,
    this.score,
    this.isWinner = false,
  });

  factory GameTeam.fromJson(Map<String, dynamic> json) {
    return GameTeam(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? '',
      abbreviation: json['abbreviation'] ?? '',
      logoURL: json['logoURL'],
      score: json['score']?.toString(),
      isWinner: json['isWinner'] ?? false,
    );
  }
}

class Game {
  final String id;
  final DateTime date;
  final GameStatus status;
  final String statusDetail;
  final GameTeam homeTeam;
  final GameTeam awayTeam;
  final String leagueName;
  final String? leagueLogoURL;
  final String sport;
  final String league;

  const Game({
    required this.id,
    required this.date,
    required this.status,
    required this.statusDetail,
    required this.homeTeam,
    required this.awayTeam,
    required this.leagueName,
    this.leagueLogoURL,
    required this.sport,
    required this.league,
  });

  bool get isLive => status == GameStatus.inProgress || status == GameStatus.halftime;
  bool get isFinal => status == GameStatus.finalResult;
  bool get isScheduled => status == GameStatus.scheduled;

  static DateTime? parseDate(String dateStr) {
    try {
      return DateTime.parse(dateStr);
    } catch (_) {
      return null;
    }
  }

  static Game? fromESPN(
    Map<String, dynamic> json, {
    required String leagueName,
    String? leagueLogoURL,
    required String sport,
    required String league,
  }) {
    final id = json['id']?.toString();
    if (id == null) return null;

    final dateStr = json['date'] ?? '';
    final date = parseDate(dateStr) ?? DateTime.now();

    final competitions = json['competitions'] as List<dynamic>? ?? [];
    if (competitions.isEmpty) return null;
    final competition = competitions.first as Map<String, dynamic>;

    // Status - check multiple locations
    final statusData = json['status'] as Map<String, dynamic>? ??
                       competition['status'] as Map<String, dynamic>?;
    final statusType = statusData?['type'] as Map<String, dynamic>?;
    final typeId = statusType?['id']?.toString() ?? '';
    final statusDetail = statusType?['shortDetail']?.toString() ??
                         statusType?['description']?.toString() ?? '';
    var status = GameStatus.fromTypeId(typeId);
    if (status == GameStatus.unknown) {
      final state = statusType?['state']?.toString() ?? '';
      status = GameStatus.fromState(state);
    }
    // If still unknown, check if game is in the future
    if (status == GameStatus.unknown) {
      final date = parseDate(json['date'] ?? '');
      if (date != null && date.isAfter(DateTime.now())) {
        status = GameStatus.scheduled;
      }
    }

    final competitors = competition['competitors'] as List<dynamic>? ?? [];
    GameTeam? homeTeam;
    GameTeam? awayTeam;

    for (final competitor in competitors) {
      final comp = competitor as Map<String, dynamic>;
      // Handle team data - can be Map or String (URL reference)
      final rawTeamData = comp['team'];
      if (rawTeamData is! Map<String, dynamic>) continue;
      final teamData = rawTeamData;
      final teamId = teamData['id']?.toString() ?? '';
      final teamName = teamData['shortDisplayName']?.toString() ?? teamData['displayName']?.toString() ?? '';
      final abbreviation = teamData['abbreviation']?.toString() ?? '';

      String? logo;
      // Try multiple logo locations - different API endpoints return logos differently
      final logos = teamData['logos'] as List<dynamic>?;
      if (logos != null && logos.isNotEmpty) {
        logo = (logos.first as Map<String, dynamic>)['href'];
      }
      logo ??= teamData['logo'] as String?;

      // Also try competitor-level logo
      logo ??= comp['logo'] as String?;
      final compLogos = comp['logos'] as List<dynamic>?;
      if (logo == null && compLogos != null && compLogos.isNotEmpty) {
        logo = (compLogos.first as Map<String, dynamic>)['href'];
      }

      // Build ESPN logo URL from team ID if no logo found
      if (logo == null && teamId.isNotEmpty) {
        logo = 'https://a.espncdn.com/i/teamlogos/$sport/500/$teamId.png';
      }

      String? score;
      final scoreValue = comp['score'];
      if (scoreValue is String) {
        score = scoreValue;
      } else if (scoreValue is Map<String, dynamic>) {
        score = scoreValue['displayValue']?.toString() ??
            (scoreValue['value'] as num?)?.toInt().toString();
      }

      final scoreData = comp['score'];
      final winner = comp['winner'] == true ||
          (scoreData is Map<String, dynamic> ? scoreData['winner'] == true : false);

      final homeAway = comp['homeAway'] ?? '';

      final gameTeam = GameTeam(
        id: teamId,
        name: teamName,
        abbreviation: abbreviation,
        logoURL: logo,
        score: score,
        isWinner: winner,
      );

      if (homeAway == 'home') {
        homeTeam = gameTeam;
      } else {
        awayTeam = gameTeam;
      }
    }

    if (homeTeam == null || awayTeam == null) return null;

    return Game(
      id: id,
      date: date,
      status: status,
      statusDetail: statusDetail,
      homeTeam: homeTeam,
      awayTeam: awayTeam,
      leagueName: leagueName,
      leagueLogoURL: leagueLogoURL,
      sport: sport,
      league: league,
    );
  }
}
