class MatchEvent {
  final String id;
  final String type; // goal, yellowCard, redCard, substitution
  final int minute;
  final String? addedTime;
  final String playerName;
  final String? assistName;
  final bool isHomeTeam;
  final String? description;

  const MatchEvent({
    required this.id,
    required this.type,
    required this.minute,
    this.addedTime,
    required this.playerName,
    this.assistName,
    required this.isHomeTeam,
    this.description,
  });

  String get displayTime {
    if (addedTime != null && addedTime!.isNotEmpty) {
      return "$minute'+$addedTime";
    }
    return "$minute'";
  }
}

class MatchStatistic {
  final String name;
  final String homeValue;
  final String awayValue;
  final double? homePercentage;
  final double? awayPercentage;

  const MatchStatistic({
    required this.name,
    required this.homeValue,
    required this.awayValue,
    this.homePercentage,
    this.awayPercentage,
  });
}

class MatchPlayer {
  final String id;
  final String name;
  final String? position;
  final int? jerseyNumber;
  final String? photoURL;
  final bool isStarting;
  final bool isHomeTeam;
  final String? rating;

  const MatchPlayer({
    required this.id,
    required this.name,
    this.position,
    this.jerseyNumber,
    this.photoURL,
    required this.isStarting,
    required this.isHomeTeam,
    this.rating,
  });
}

class MatchLineup {
  final String formation;
  final List<MatchPlayer> starters;
  final List<MatchPlayer> substitutes;
  final bool isHomeTeam;

  const MatchLineup({
    required this.formation,
    required this.starters,
    required this.substitutes,
    required this.isHomeTeam,
  });
}

class MatchDetail {
  final String id;
  final String? venue;
  final String? referee;
  final int? attendance;
  final List<MatchEvent> events;
  final List<MatchStatistic> statistics;
  final MatchLineup? homeLineup;
  final MatchLineup? awayLineup;

  const MatchDetail({
    required this.id,
    this.venue,
    this.referee,
    this.attendance,
    this.events = const [],
    this.statistics = const [],
    this.homeLineup,
    this.awayLineup,
  });
}

class MatchMedia {
  final String id;
  final String title;
  final String? thumbnailURL;
  final String? videoURL;
  final String? articleURL;
  final String source;
  final DateTime? publishedAt;
  final bool isVideo;

  const MatchMedia({
    required this.id,
    required this.title,
    this.thumbnailURL,
    this.videoURL,
    this.articleURL,
    required this.source,
    this.publishedAt,
    required this.isVideo,
  });
}
