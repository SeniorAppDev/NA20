import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../models/team.dart';
import '../models/transfer.dart';
import '../models/sport_league.dart';
import 'cached_image.dart';
import 'follow_button.dart';

class TeamRow extends StatelessWidget {
  final Team team;
  final bool isFollowing;
  final VoidCallback onFollowTap;
  final VoidCallback? onTap;

  const TeamRow({
    super.key,
    required this.team,
    required this.isFollowing,
    required this.onFollowTap,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Row(
          children: [
            TeamLogo(url: team.logoURL, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    team.displayName,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (team.venue != null)
                    Text(
                      team.venue!,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
            FollowButton(
              isFollowing: isFollowing,
              onPressed: onFollowTap,
              style: FollowButtonStyle.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class PlayerRow extends StatelessWidget {
  final PlayerSearchResult player;
  final bool isFollowing;
  final VoidCallback onFollowTap;
  final VoidCallback? onTap;

  const PlayerRow({
    super.key,
    required this.player,
    required this.isFollowing,
    required this.onFollowTap,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Row(
          children: [
            PlayerPhoto(url: player.imageURL, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    player.club,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            FollowButton(
              isFollowing: isFollowing,
              onPressed: onFollowTap,
              style: FollowButtonStyle.compact,
            ),
          ],
        ),
      ),
    );
  }
}

class LeagueRow extends StatelessWidget {
  final SportLeague league;
  final bool isFollowing;
  final VoidCallback onFollowTap;
  final VoidCallback? onTap;

  const LeagueRow({
    super.key,
    required this.league,
    required this.isFollowing,
    required this.onFollowTap,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.textTertiary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                league.flagEmoji,
                style: const TextStyle(fontSize: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    league.displayName,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    league.country,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            FollowButton(
              isFollowing: isFollowing,
              onPressed: onFollowTap,
              style: FollowButtonStyle.compact,
            ),
          ],
        ),
      ),
    );
  }
}
