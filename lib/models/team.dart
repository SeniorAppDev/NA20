class Team {
  final String id;
  final String name;
  final String displayName;
  final String abbreviation;
  final String? logoURL;
  final String sport;
  final String league;
  final String? color;
  final String? venue;

  const Team({
    required this.id,
    required this.name,
    required this.displayName,
    required this.abbreviation,
    this.logoURL,
    required this.sport,
    required this.league,
    this.color,
    this.venue,
  });

  Map<String, String> toStorageDict() {
    final dict = <String, String>{
      'id': id,
      'name': name,
      'displayName': displayName,
      'abbreviation': abbreviation,
      'sport': sport,
      'league': league,
    };
    if (logoURL != null) dict['logoURL'] = logoURL!;
    if (color != null) dict['color'] = color!;
    return dict;
  }

  static Team? fromESPN(Map<String, dynamic> json, {required String sport, required String league}) {
    final teamData = json['team'] as Map<String, dynamic>? ?? json;

    final rawId = teamData['id']?.toString();
    if (rawId == null || rawId.isEmpty) return null;
    final id = '$sport-$league-$rawId';

    final displayName = teamData['displayName'] as String? ?? '';
    final name = teamData['name'] ?? teamData['shortDisplayName'] ?? displayName;
    if (displayName.isEmpty) return null;

    final logos = teamData['logos'] as List<dynamic>?;
    String? logo;
    if (logos != null && logos.isNotEmpty) {
      logo = (logos.first as Map<String, dynamic>)['href'];
    }
    // Also try direct logo field
    logo ??= teamData['logo'] as String?;
    // Build ESPN logo URL from team ID if no logo found
    if (logo == null && rawId.isNotEmpty) {
      logo = 'https://a.espncdn.com/i/teamlogos/$sport/500/$rawId.png';
    }

    final abbreviation = teamData['abbreviation'] ?? '';
    final color = teamData['color'];
    final venueData = teamData['venue'] as Map<String, dynamic>?;
    final venueName = venueData?['fullName'];

    return Team(
      id: id,
      name: name,
      displayName: displayName,
      abbreviation: abbreviation,
      logoURL: logo,
      sport: sport,
      league: league,
      color: color,
      venue: venueName,
    );
  }

  static Team? fromStorageDict(Map<String, String> dict) {
    final id = dict['id'];
    if (id == null) return null;
    return Team(
      id: id,
      name: dict['name'] ?? '',
      displayName: dict['displayName'] ?? '',
      abbreviation: dict['abbreviation'] ?? '',
      logoURL: dict['logoURL'],
      sport: dict['sport'] ?? '',
      league: dict['league'] ?? '',
      color: dict['color'],
      venue: null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Team && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
