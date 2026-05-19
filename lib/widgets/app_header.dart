import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/theme/app_colors.dart';

class AppHeader extends StatelessWidget {
  const AppHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 52,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.headerGradientTop,
                AppColors.headerGradientMid,
                AppColors.headerGradientBottom,
              ],
              stops: [0.0, 0.3, 1.0],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SvgPicture.asset(
              'assets/images/logo_long.svg',
              height: 33.6,
              fit: BoxFit.contain,
            ),
          ),
        ),
        Container(
          height: 3,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.blueShineStart,
                AppColors.blueShineMid,
                AppColors.blueShineEnd,
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        ),
      ],
    );
  }
}
