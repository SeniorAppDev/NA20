import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/transfer.dart';

class TransferMarktService {
  static final TransferMarktService _instance = TransferMarktService._();
  static TransferMarktService get instance => _instance;

  TransferMarktService._();

  // Using FotMob API for transfers (same as Swift app)
  static const String _baseURL = 'https://www.fotmob.com/api';

  final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  Future<Map<String, dynamic>?> _fetch(String url) async {
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        },
      ).timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>?;
      }
    } catch (_) {}
    return null;
  }

  Future<List<Transfer>> getLatestTransfers() async {
    final url = '$_baseURL/transfers';
    final data = await _fetch(url);

    if (data == null) return [];

    // API returns transfers in "transfers" key (matching Swift implementation)
    final transfers = data['transfers'] as List<dynamic>?;
    if (transfers == null) return [];

    return transfers.map((t) {
      final transfer = t as Map<String, dynamic>;
      return _parseTransfer(transfer);
    }).whereType<Transfer>().toList();
  }

  Transfer? _parseTransfer(Map<String, dynamic> json) {
    final name = json['name'] as String?;
    if (name == null || name.isEmpty) return null;

    final playerId = json['playerId']?.toString();

    // Position
    final positionData = json['position'] as Map<String, dynamic>?;
    final position = positionData?['label'] as String?;

    // Clubs
    final fromClub = json['fromClub'] as String? ?? '';
    final fromClubId = json['fromClubId']?.toString();
    final toClub = json['toClub'] as String? ?? '';
    final toClubId = json['toClubId']?.toString();

    // Fee
    final feeData = json['fee'] as Map<String, dynamic>?;
    String? feeText = feeData?['feeText'] as String?;
    final feeValue = feeData?['value'] as int?;
    if (feeValue != null && feeValue > 0) {
      if (feeValue >= 1000000) {
        feeText = '€${(feeValue / 1000000).toStringAsFixed(1)}M';
      } else if (feeValue >= 1000) {
        feeText = '€${(feeValue / 1000).toStringAsFixed(0)}K';
      } else {
        feeText = '€$feeValue';
      }
    }

    // Transfer type
    final typeData = json['transferType'] as Map<String, dynamic>?;
    final typeText = typeData?['text'] as String? ?? '';
    final onLoan = json['onLoan'] as bool? ?? false;

    TransferType transferType;
    if (onLoan || typeText.toLowerCase().contains('loan')) {
      if (typeText.toLowerCase().contains('return')) {
        transferType = TransferType.loanReturn;
      } else {
        transferType = TransferType.loan;
      }
    } else if (typeText.toLowerCase().contains('free')) {
      transferType = TransferType.freeAgent;
    } else {
      transferType = TransferType.contract;
    }

    // Dates
    final dateStr = json['transferDate'] as String?;
    DateTime? date;
    if (dateStr != null) {
      try {
        date = DateTime.parse(dateStr);
      } catch (_) {}
    }

    final toDateStr = json['toDate'] as String?;
    DateTime? contractEndDate;
    if (toDateStr != null) {
      try {
        contractEndDate = DateTime.parse(toDateStr);
      } catch (_) {}
    }

    // Market value
    final marketValue = json['marketValue'] as int?;
    String? marketValueStr;
    if (marketValue != null) {
      if (marketValue >= 1000000) {
        marketValueStr = '€${(marketValue / 1000000).toStringAsFixed(1)}M';
      } else if (marketValue >= 1000) {
        marketValueStr = '€${(marketValue / 1000).toStringAsFixed(0)}K';
      } else {
        marketValueStr = '€$marketValue';
      }
    }

    return Transfer(
      id: '${playerId ?? 0}-${DateTime.now().millisecondsSinceEpoch}',
      playerName: name,
      playerId: playerId,
      playerImageURL: playerId != null ? Transfer.playerImageURLFromId(playerId) : null,
      position: position,
      age: null,
      nationality: null,
      nationalityCode: null,
      fromClub: fromClub,
      fromClubId: fromClubId,
      fromClubLogoURL: fromClubId != null ? Transfer.clubLogoURLFromId(fromClubId) : null,
      toClub: toClub,
      toClubId: toClubId,
      toClubLogoURL: toClubId != null ? Transfer.clubLogoURLFromId(toClubId) : null,
      fee: feeText,
      marketValue: marketValueStr,
      transferType: transferType,
      date: date,
      contractEndDate: contractEndDate,
      source: 'fotmob.com',
    );
  }

  Future<List<TransferNews>> getTransferNews() async {
    const url = 'https://www.transfermarkt.com/rss/news';
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
        },
      ).timeout(_timeout);

      if (response.statusCode != 200) return [];

      return _parseRSSFeed(response.body);
    } catch (_) {
      return [];
    }
  }

  List<TransferNews> _parseRSSFeed(String xmlString) {
    final news = <TransferNews>[];
    final items = xmlString.split('<item>').skip(1);

    for (final item in items) {
      final title = _extractCDATA(item, 'title');
      final link = _extractTag(item, 'link');
      final description = _extractCDATA(item, 'description');

      if (title == null || link == null || description == null) continue;

      DateTime? published;
      final pubDateStr = _extractTag(item, 'pubDate');
      if (pubDateStr != null) {
        try {
          final parts = pubDateStr.split(' ');
          if (parts.length >= 5) {
            final day = int.tryParse(parts[1]) ?? 1;
            final monthStr = parts[2];
            final year = int.tryParse(parts[3]) ?? 2026;
            final timeParts = parts[4].split(':');

            const months = {'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
                           'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12};
            final month = months[monthStr] ?? 1;

            final hour = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '0') ?? 0;
            final minute = int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;

            published = DateTime(year, month, day, hour, minute);
          }
        } catch (_) {}
      }

      news.add(TransferNews(
        id: link.trim(),
        title: _cleanString(title),
        description: _cleanString(description),
        link: link.trim(),
        published: published,
      ));
    }

    return news;
  }

  String? _extractCDATA(String text, String tag) {
    final startPattern = '<$tag>';
    final endPattern = '</$tag>';

    final startIndex = text.indexOf(startPattern);
    if (startIndex == -1) return null;

    final endIndex = text.indexOf(endPattern, startIndex);
    if (endIndex == -1) return null;

    var content = text.substring(startIndex + startPattern.length, endIndex);
    content = content.replaceAll('<![CDATA[', '').replaceAll(']]>', '');
    return content;
  }

  String? _extractTag(String text, String tag) {
    final startPattern = '<$tag>';
    final endPattern = '</$tag>';

    final startIndex = text.indexOf(startPattern);
    if (startIndex == -1) return null;

    final endIndex = text.indexOf(endPattern, startIndex);
    if (endIndex == -1) return null;

    return text.substring(startIndex + startPattern.length, endIndex).trim();
  }

  String _cleanString(String text) {
    return text
        .replaceAll('&rsquo;', "'")
        .replaceAll('&lsquo;', "'")
        .replaceAll('&amp;', '&')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&eacute;', 'é')
        .trim();
  }
}
