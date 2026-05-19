import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../models/game.dart';
import 'cached_image.dart';
import '../core/utils/extensions.dart';

class GameRow extends StatelessWidget {
  final Game game;
  final VoidCallback? onTap;
  final bool showLeague;

  const GameRow({
    super.key,
    required this.game,
    this.onTap,
    this.showLeague = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // Status column
            SizedBox(
              width: 50,
              child: _buildStatus(),
            ),
            const SizedBox(width: 8),
            // Teams column
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTeamRow(game.homeTeam, game.isFinal),
                  const SizedBox(height: 4),
                  _buildTeamRow(game.awayTeam, game.isFinal),
                ],
              ),
            ),
            // Score column (if applicable)
            if (!game.isScheduled) ...[
              const SizedBox(width: 8),
              Column(
                children: [
                  _buildScore(game.homeTeam),
                  const SizedBox(height: 4),
                  _buildScore(game.awayTeam),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatus() {
    if (game.isLive) {
      return Column(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.liveRed,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            game.statusDetail,
            style: const TextStyle(
              color: AppColors.liveRed,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      );
    } else if (game.isFinal) {
      return const Text(
        'FT',
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        textAlign: TextAlign.center,
      );
    } else {
      return Text(
        game.date.formattedTime,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
        ),
        textAlign: TextAlign.center,
      );
    }
  }

  Widget _buildTeamRow(GameTeam team, bool isFinal) {
    return Row(
      children: [
        TeamLogo(url: team.logoURL, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            team.name,
            style: TextStyle(
              color: isFinal && team.isWinner
                  ? AppColors.textPrimary
                  : isFinal
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
              fontSize: 14,
              fontWeight: isFinal && team.isWinner ? FontWeight.w600 : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildScore(GameTeam team) {
    return SizedBox(
      width: 24,
      child: Text(
        team.score ?? '-',
        style: TextStyle(
          color: game.isFinal && team.isWinner
              ? AppColors.textPrimary
              : game.isFinal
                  ? AppColors.textSecondary
                  : game.isLive
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
          fontSize: 14,
          fontWeight: game.isFinal && team.isWinner ? FontWeight.w600 : FontWeight.normal,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class CompactGameRow extends StatelessWidget {
  final Game game;
  final VoidCallback? onTap;

  const CompactGameRow({
    super.key,
    required this.game,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Row(
          children: [
            // Time/Status
            SizedBox(
              width: 45,
              child: _buildStatus(),
            ),
            const SizedBox(width: 8),
            // Home team
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: Text(
                      game.homeTeam.abbreviation.isNotEmpty
                          ? game.homeTeam.abbreviation
                          : game.homeTeam.name,
                      style: TextStyle(
                        color: game.isFinal && game.homeTeam.isWinner
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: game.isFinal && game.homeTeam.isWinner
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  TeamLogo(url: game.homeTeam.logoURL, size: 18),
                ],
              ),
            ),
            // Score
            Container(
              width: 50,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                game.isScheduled
                    ? 'vs'
                    : '${game.homeTeam.score ?? 0} - ${game.awayTeam.score ?? 0}',
                style: TextStyle(
                  color: game.isLive ? AppColors.liveRed : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            // Away team
            Expanded(
              child: Row(
                children: [
                  TeamLogo(url: game.awayTeam.logoURL, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      game.awayTeam.abbreviation.isNotEmpty
                          ? game.awayTeam.abbreviation
                          : game.awayTeam.name,
                      style: TextStyle(
                        color: game.isFinal && game.awayTeam.isWinner
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: game.isFinal && game.awayTeam.isWinner
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatus() {
    if (game.isLive) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppColors.liveRed,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            game.statusDetail,
            style: const TextStyle(
              color: AppColors.liveRed,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    } else if (game.isFinal) {
      return const Text(
        'FT',
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
        ),
      );
    } else {
      return Text(
        game.date.formattedTime,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 11,
        ),
      );
    }
  }
}
