import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:provider/provider.dart';
import 'dart:ui';
import '../core/theme/app_colors.dart';
import '../core/theme/theme_provider.dart';
import '../services/storage_service.dart';
import '../services/localizer.dart';
import '../widgets/app_header.dart';
import 'home/home_view.dart';
import 'calendar/calendar_view.dart';
import 'news/news_view.dart';
import 'settings/settings_view.dart';
import 'search/search_view.dart';

class MainTabView extends StatefulWidget {
  final int initialIndex;

  const MainTabView({super.key, this.initialIndex = 0});

  @override
  State<MainTabView> createState() => _MainTabViewState();
}

class _MainTabViewState extends State<MainTabView> {
  late int _selectedIndex;

  ThemeProvider get _theme =>
      Provider.of<ThemeProvider>(context, listen: false);

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
    _requestNotificationPermissionIfNeeded();
  }

  Future<void> _requestNotificationPermissionIfNeeded() async {
    final storage = StorageService.instance;
    if (storage.notificationPermissionRequested) return;

    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;

    await OneSignal.Notifications.requestPermission(true);
    await storage.markNotificationPermissionRequested();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final l = Localizer.instance;

    return Scaffold(
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: theme.pageGradient,
            ),
          ),

          SafeArea(
            bottom: false,
            child: Column(
              children: [
                const AppHeader(),

                Expanded(
                  child: _buildCurrentScreen(),
                ),
              ],
            ),
          ),

          Positioned(
            left: 12,
            right: 12,
            bottom: bottomPadding > 0 ? bottomPadding - 8 : 8,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      vertical: 8, horizontal: 8),
                  decoration: BoxDecoration(
                    color: theme.surface.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                          child: _buildNavItem(
                              0, Icons.home_filled, l.t('tab.home'))),
                      Expanded(
                          child: _buildNavItem(
                              1, Icons.calendar_today_rounded, l.t('tab.calendar'))),
                      Expanded(
                          child: _buildNavItem(
                              2, Icons.newspaper_rounded, l.t('tab.news'))),
                      Expanded(
                          child: _buildNavItem(
                              3, Icons.settings_rounded, l.t('tab.settings'))),
                      Expanded(
                          child: _buildNavItem(
                              4, Icons.search_rounded, l.t('search.title'))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentScreen() {
    switch (_selectedIndex) {
      case 0:
        return HomeView(
          onNavigateToSearch: () => setState(() => _selectedIndex = 4),
        );
      case 1:
        return const CalendarView();
      case 2:
        return const NewsView();
      case 3:
        return const SettingsView();
      case 4:
        return const SearchView();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _selectedIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? context.watch<ThemeProvider>().surfaceLight
              : Colors.transparent,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? AppColors.primary : Colors.white,
              size: 24,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppColors.primary : Colors.white,
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
