class StandingEntry {
  final String id;
  final String teamId;
  final String teamName;
  final String teamAbbreviation;
  final String? teamLogoURL;
  final int position;
  final int wins;
  final int losses;
  final int draws;
  final int points;
  final int gamesPlayed;
  final int goalDifference;

  const StandingEntry({
    required this.id,
    required this.teamId,
    required this.teamName,
    required this.teamAbbreviation,
    this.teamLogoURL,
    required this.position,
    required this.wins,
    required this.losses,
    required this.draws,
    required this.points,
    required this.gamesPlayed,
    required this.goalDifference,
  });

  static StandingEntry? fromESPN(Map<String, dynamic> json) {
    final teamData = json['team'] as Map<String, dynamic>?;
    if (teamData == null) return null;
    final teamId = teamData['id']?.toString();
    if (teamId == null) return null;

    final logos = teamData['logos'] as List<dynamic>?;
    String? logoURL;
    if (logos != null && logos.isNotEmpty) {
      logoURL = (logos.first as Map<String, dynamic>)['href'];
    }

    final stats = json['stats'] as List<dynamic>? ?? [];
    final statMap = <String, String>{};
    for (final stat in stats) {
      final s = stat as Map<String, dynamic>;
      final name = s['name'] as String?;
      final displayValue = s['displayValue']?.toString();
      if (name != null && displayValue != null) {
        statMap[name] = displayValue;
      }
    }

    return StandingEntry(
      id: teamId,
      teamId: teamId,
      teamName: teamData['displayName'] ?? '',
      teamAbbreviation: teamData['abbreviation'] ?? '',
      teamLogoURL: logoURL,
      position: int.tryParse(statMap['rank'] ?? '0') ?? 0,
      wins: int.tryParse(statMap['wins'] ?? '0') ?? 0,
      losses: int.tryParse(statMap['losses'] ?? '0') ?? 0,
      draws: int.tryParse(statMap['ties'] ?? statMap['draws'] ?? '0') ?? 0,
      points: int.tryParse(statMap['points'] ?? '0') ?? 0,
      gamesPlayed: int.tryParse(statMap['gamesPlayed'] ?? '0') ?? 0,
      goalDifference: int.tryParse(statMap['pointDifferential'] ?? statMap['goalDifference'] ?? '0') ?? 0,
    );
  }
}
