enum TransferType {
  transfer,
  loan,
  loanReturn,
  freeAgent,
  contract;

  String get displayName {
    switch (this) {
      case TransferType.transfer:
        return 'Transfer';
      case TransferType.loan:
        return 'Loan';
      case TransferType.loanReturn:
        return 'Loan Return';
      case TransferType.freeAgent:
        return 'Free Agent';
      case TransferType.contract:
        return 'Transfer';
    }
  }

  bool get isConfirmed => true;
}

class Transfer {
  final String id;
  final String playerName;
  final String? playerId;
  final String? playerImageURL;
  final String? position;
  final int? age;
  final String? nationality;
  final String? nationalityCode;
  final String fromClub;
  final String? fromClubId;
  final String? fromClubLogoURL;
  final String toClub;
  final String? toClubId;
  final String? toClubLogoURL;
  final String? fee;
  final String? marketValue;
  final TransferType transferType;
  final DateTime? date;
  final DateTime? contractEndDate;
  final String? source;

  const Transfer({
    required this.id,
    required this.playerName,
    this.playerId,
    this.playerImageURL,
    this.position,
    this.age,
    this.nationality,
    this.nationalityCode,
    required this.fromClub,
    this.fromClubId,
    this.fromClubLogoURL,
    required this.toClub,
    this.toClubId,
    this.toClubLogoURL,
    this.fee,
    this.marketValue,
    required this.transferType,
    this.date,
    this.contractEndDate,
    this.source,
  });

  String get timeAgo {
    if (date == null) return '';
    final interval = DateTime.now().difference(date!);
    final minutes = interval.inMinutes;
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    if (hours < 24) return '$hours h';
    final days = hours ~/ 24;
    return '$days d';
  }

  bool get isFreeTransfer {
    if (fee == null) return false;
    final lower = fee!.toLowerCase();
    return lower.contains('free') || lower == '-' || lower.isEmpty;
  }

  bool get isLoan => transferType == TransferType.loan || transferType == TransferType.loanReturn;

  String? get contractDuration {
    if (contractEndDate == null) return null;
    final now = DateTime.now();
    final months = (contractEndDate!.year - now.year) * 12 + (contractEndDate!.month - now.month);
    if (months <= 0) return null;
    if (months < 12) {
      return '$months months';
    } else {
      final years = months / 12.0;
      if (years == years.roundToDouble()) {
        return '${years.toInt()} years';
      } else {
        return '${years.toStringAsFixed(1)} years';
      }
    }
  }

  String get feeDisplay {
    if (isLoan) return 'Loan';
    if (fee != null && fee!.isNotEmpty && fee != '-') {
      final lower = fee!.toLowerCase();
      if (lower.contains('free')) return 'Free';
      return fee!;
    }
    return 'Free';
  }

  bool get hasPaidFee {
    if (fee == null || fee!.isEmpty || fee == '-') return false;
    final lower = fee!.toLowerCase();
    return !lower.contains('free') && !isLoan;
  }

  String? get positionAndAge {
    final parts = <String>[];
    if (position != null && position!.isNotEmpty) {
      parts.add(position!);
    }
    if (age != null) {
      parts.add('$age y.o.');
    }
    return parts.isEmpty ? null : parts.join(', ');
  }

  static String playerImageURLFromId(String playerId) =>
      'https://images.fotmob.com/image_resources/playerimages/$playerId.png';

  static String clubLogoURLFromId(String clubId) =>
      'https://images.fotmob.com/image_resources/logo/teamlogo/$clubId.png';

  static String countryFlagURLFromCode(String countryCode) =>
      'https://images.fotmob.com/image_resources/logo/teamlogo/${countryCode.toLowerCase()}.png';
}

class TransferNews {
  final String id;
  final String title;
  final String description;
  final String link;
  final DateTime? published;

  const TransferNews({
    required this.id,
    required this.title,
    required this.description,
    required this.link,
    this.published,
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
}

class PlayerSearchResult {
  final String id;
  final String name;
  final String club;
  final String? imageURL;
  final String? nationalityImageURL;

  const PlayerSearchResult({
    required this.id,
    required this.name,
    required this.club,
    this.imageURL,
    this.nationalityImageURL,
  });
}
