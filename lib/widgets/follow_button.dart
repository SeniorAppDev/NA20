import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../services/localizer.dart';

enum FollowButtonStyle { outline, filled, compact }

class FollowButton extends StatefulWidget {
  final bool isFollowing;
  final VoidCallback onPressed;
  final FollowButtonStyle style;

  const FollowButton({
    super.key,
    required this.isFollowing,
    required this.onPressed,
    this.style = FollowButtonStyle.compact,
  });

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  @override
  Widget build(BuildContext context) {
    // Match Swift FollowButton exactly:
    // - "Follow" state: glass background with yellow border, white text
    // - "Following" state: filled yellow background with dark text
    // - No checkmark icon
    return GestureDetector(
      onTap: widget.onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: EdgeInsets.symmetric(
          horizontal: widget.style == FollowButtonStyle.compact ? 16 : 16,
          vertical: widget.style == FollowButtonStyle.compact ? 7 : 7,
        ),
        decoration: BoxDecoration(
          color: widget.isFollowing ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: widget.isFollowing ? Colors.black : Colors.white,
          ),
          child: Text(widget.isFollowing ? Localizer.instance.t('common.following') : Localizer.instance.t('common.follow')),
        ),
      ),
    );
  }
}
