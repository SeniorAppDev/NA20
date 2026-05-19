class LeagueLeader {
  final String id;
  final String athleteName;
  final String? athletePhotoURL;
  final String teamName;
  final String? teamLogoURL;
  final int value;

  LeagueLeader({
    required this.id,
    required this.athleteName,
    this.athletePhotoURL,
    required this.teamName,
    this.teamLogoURL,
    required this.value,
  });

  factory LeagueLeader.fromESPN(Map<String, dynamic> json) {
    final athlete = json['athlete'] as Map<String, dynamic>? ?? {};
    final athleteId = athlete['id']?.toString() ?? '';
    final displayName = athlete['displayName'] as String? ?? '';

    // Get headshot - can be string or map
    String? headshot;
    final headshotVal = athlete['headshot'];
    if (headshotVal is String) {
      headshot = headshotVal;
    } else if (headshotVal is Map) {
      headshot = headshotVal['href'] as String?;
    }

    // Get team info - can be in json or nested in athlete
    final team = json['team'] as Map<String, dynamic>? ??
                 athlete['team'] as Map<String, dynamic>? ?? {};
    final teamName = team['shortDisplayName'] as String? ??
                     team['displayName'] as String? ?? '';

    // Get team logo
    String? teamLogo;
    final logos = team['logos'] as List<dynamic>?;
    if (logos != null && logos.isNotEmpty) {
      teamLogo = (logos.first as Map<String, dynamic>)['href'] as String?;
    }

    final value = (json['value'] as num?)?.toInt() ?? 0;

    return LeagueLeader(
      id: athleteId,
      athleteName: displayName,
      athletePhotoURL: headshot,
      teamName: teamName,
      teamLogoURL: teamLogo,
      value: value,
    );
  }
}
