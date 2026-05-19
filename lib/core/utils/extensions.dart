import 'package:intl/intl.dart';

extension DateTimeExtension on DateTime {
  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(this);

    if (difference.inDays > 365) {
      final years = (difference.inDays / 365).floor();
      return '${years}y ago';
    } else if (difference.inDays > 30) {
      final months = (difference.inDays / 30).floor();
      return '${months}mo ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  String get formattedDate {
    return DateFormat('MMM d, yyyy').format(this);
  }

  String get formattedTime {
    return DateFormat('h:mm a').format(this);
  }

  String get formattedDateTime {
    return DateFormat('MMM d, h:mm a').format(this);
  }

  String get dayLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(year, month, day);

    if (date == today) {
      return 'Today';
    } else if (date == today.add(const Duration(days: 1))) {
      return 'Tomorrow';
    } else if (date == today.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    } else {
      final diff = date.difference(today).inDays;
      if (diff > 0 && diff <= 7) {
        return 'In $diff days';
      } else if (diff < 0 && diff >= -7) {
        return '${-diff} days ago';
      }
      return DateFormat('EEE, MMM d').format(this);
    }
  }

  bool get isToday {
    final now = DateTime.now();
    return year == now.year && month == now.month && day == now.day;
  }

  bool get isTomorrow {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return year == tomorrow.year && month == tomorrow.month && day == tomorrow.day;
  }
}

extension StringExtension on String {
  String get capitalized {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1)}';
  }

  String get shortName {
    final parts = split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}. ${parts.last}';
    }
    return this;
  }
}
