class Article {
  final String id;
  final String headline;
  final String description;
  final String? imageURL;
  final DateTime? published;
  final String? linkURL;
  final String leagueName;
  final String sport;
  final String league;

  const Article({
    required this.id,
    required this.headline,
    required this.description,
    this.imageURL,
    this.published,
    this.linkURL,
    required this.leagueName,
    required this.sport,
    required this.league,
  });

  String get timeAgo {
    if (published == null) return '';
    final interval = DateTime.now().difference(published!);
    final minutes = interval.inMinutes;
    if (minutes < 60) return '${minutes}m ago';
    final hours = minutes ~/ 60;
    if (hours < 24) return '${hours}h ago';
    final days = hours ~/ 24;
    return '${days}d ago';
  }

  static Article? fromESPN(
    Map<String, dynamic> json, {
    required String leagueName,
    required String sport,
    required String league,
  }) {
    final headline = json['headline'] ?? '';
    final description = json['description'] ?? '';

    final images = json['images'] as List<dynamic>?;
    final imageURL = images != null && images.isNotEmpty
        ? (images.first as Map<String, dynamic>)['url']
        : null;

    final links = json['links'] as Map<String, dynamic>?;
    final web = links?['web'] as Map<String, dynamic>?;
    final linkURL = web?['href'];

    final dateStr = json['published'] ?? '';
    DateTime? published;
    try {
      published = DateTime.parse(dateStr);
    } catch (_) {}

    return Article(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      headline: headline,
      description: description,
      imageURL: imageURL,
      published: published,
      linkURL: linkURL,
      leagueName: leagueName,
      sport: sport,
      league: league,
    );
  }
}
