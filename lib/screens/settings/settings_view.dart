import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/web_view_sheet.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    final followingCount = storage.followedTeams.length +
        storage.followedPlayers.length +
        storage.followedLeagues.length;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 140),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.t('settings.title'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 24),
              // Display section
              _buildSectionHeader(l.t('settings.display')),
              const SizedBox(height: 8),
              GlassBackground(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _buildSettingsRow(
                      icon: Icons.people,
                      title: l.t('settings.following'),
                      badge: followingCount > 0 ? '$followingCount' : null,
                      badgeColor: theme.surfaceLight,
                      onTap: () => _showFollowingSettings(context),
                    ),
                    Divider(color: theme.divider, height: 1, indent: 54),
                    _buildSettingsRow(
                      icon: Icons.notifications,
                      title: l.t('settings.notifications'),
                      onTap: () => _showNotificationsSettings(context),
                    ),
                    Divider(color: theme.divider, height: 1, indent: 54),
                    _buildSettingsRow(
                      icon: Icons.sensors,
                      title: l.t('settings.live_activities'),
                      onTap: () => _showLiveActivitiesSettings(context),
                    ),
                    Divider(color: theme.divider, height: 1, indent: 54),
                    _buildSettingsRow(
                      icon: Icons.brush,
                      title: l.t('settings.themes'),
                      showDot: true,
                      onTap: () => _showThemesSettings(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Language section
              _buildSectionHeader(l.t('settings.language')),
              const SizedBox(height: 8),
              _buildLanguageSelector(context, storage),
              const SizedBox(height: 24),
              // Legal section
              _buildSectionHeader(l.t('settings.legal')),
              const SizedBox(height: 8),
              GlassBackground(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _buildSettingsRow(
                      icon: Icons.pan_tool,
                      title: l.t('settings.privacy'),
                      onTap: () => _showWebViewSheet(context, l.t('settings.privacy'), 'https://betrepublicapp.com/privacy-policy/'),
                    ),
                    Divider(color: theme.divider, height: 1, indent: 54),
                    _buildSettingsRow(
                      icon: Icons.description,
                      title: l.t('settings.terms'),
                      onTap: () => _showWebViewSheet(context, l.t('settings.terms'), 'https://betrepublicapp.com/terms-conditions/'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Account section
              _buildSectionHeader(l.t('settings.account')),
              const SizedBox(height: 8),
              GlassBackground(
                padding: EdgeInsets.zero,
                child: _buildSettingsRow(
                  icon: Icons.delete,
                  title: l.t('settings.reset'),
                  titleColor: AppColors.error,
                  iconColor: AppColors.error,
                  showChevron: false,
                  onTap: () => _showResetConfirmation(context),
                ),
              ),
              const SizedBox(height: 32),
              // App version
              Center(
                child: Text(
                  'Bet Republic v1.0.0',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildSettingsRow({
    required IconData icon,
    required String title,
    Color? titleColor,
    Color? iconColor,
    String? badge,
    Color? badgeColor,
    bool showDot = false,
    bool showChevron = true,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(
              icon,
              color: iconColor ?? AppColors.textSecondary,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: titleColor ?? AppColors.textPrimary,
                  fontSize: 15,
                ),
              ),
            ),
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor ?? AppColors.navySurfaceLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (showDot) ...[
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (showChevron)
              const Icon(
                Icons.chevron_right,
                color: Colors.white,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageSelector(BuildContext context, StorageService storage) {
    final languages = [
      {'code': 'EN', 'flag': 'assets/images/flag_gb.png', 'label': 'EN'},
      {'code': 'DE', 'flag': 'assets/images/flag_de.png', 'label': 'DE'},
      {'code': 'IT', 'flag': 'assets/images/flag_it.png', 'label': 'IT'},
      {'code': 'ES', 'flag': 'assets/images/flag_es.png', 'label': 'ES'},
    ];

    return GlassBackground(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        children: languages.map((lang) {
          final isSelected = storage.selectedLanguage == lang['code'];
          return Expanded(
            child: GestureDetector(
              onTap: () {
                storage.setLanguage(lang['code']!);
                Localizer.instance.setLanguage(lang['code']!);
              },
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: isSelected
                          ? Border.all(
                              color: AppColors.primary,
                              width: 2.5,
                            )
                          : null,
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        lang['flag']!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lang['label']!,
                    style: TextStyle(
                      color: isSelected ? AppColors.primary : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _showFollowingSettings(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FollowingSettingsView()),
    );
  }

  void _showNotificationsSettings(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationsSettingsView()),
    );
  }

  void _showLiveActivitiesSettings(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LiveActivitiesSettingsView()),
    );
  }

  void _showThemesSettings(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ThemesSettingsView()),
    );
  }

  void _showWebViewSheet(BuildContext context, String title, String url) {
    showWebViewSheet(context, title, url);
  }

  void _showResetConfirmation(BuildContext context) {
    final l = Localizer.instance;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.read<ThemeProvider>().surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          l.t('settings.reset_title'),
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w600),
        ),
        content: Text(
          l.t('settings.reset_message'),
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.t('common.cancel'), style: const TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              context.read<StorageService>().resetAll();
              Navigator.pop(context);
            },
            child: Text(l.t('settings.reset_confirm'), style: const TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }
}

// MARK: - Following Settings View

class FollowingSettingsView extends StatefulWidget {
  const FollowingSettingsView({super.key});

  @override
  State<FollowingSettingsView> createState() => _FollowingSettingsViewState();
}

class _FollowingSettingsViewState extends State<FollowingSettingsView> {
  int _selectedTab = 0;
  bool _isEditing = false;

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.t('following.title'),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_hasItems(storage))
                      GestureDetector(
                        onTap: () => setState(() => _isEditing = !_isEditing),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: theme.surfaceLight,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            _isEditing ? l.t('following.done') : l.t('following.edit'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: () {
                        // Navigate to search
                      },
                      child: const Icon(Icons.search, color: Colors.white, size: 22),
                    ),
                  ],
                ),
              ),
              // Segmented control
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.navySurfaceLight.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      _buildSegmentTab(0, '${l.t('search.teams')} (${storage.followedTeams.length})'),
                      _buildSegmentTab(1, '${l.t('search.players')} (${storage.followedPlayers.length})'),
                      _buildSegmentTab(2, '${l.t('search.leagues')} (${storage.followedLeagues.length})'),
                    ],
                  ),
                ),
              ),
              // Content
              Expanded(
                child: _selectedTab == 0
                    ? _buildTeamsTab(storage, theme)
                    : _selectedTab == 1
                        ? _buildPlayersTab(storage, theme)
                        : _buildLeaguesTab(storage, theme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _hasItems(StorageService storage) {
    switch (_selectedTab) {
      case 0:
        return storage.followedTeams.isNotEmpty;
      case 1:
        return storage.followedPlayers.isNotEmpty;
      case 2:
        return storage.followedLeagues.isNotEmpty;
      default:
        return false;
    }
  }

  Widget _buildSegmentTab(int index, String title) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _selectedTab = index;
          _isEditing = false;
        }),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.navySurfaceLight : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            title,
            style: TextStyle(
              color: isSelected ? Colors.white : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTeamsTab(StorageService storage, ThemeProvider theme) {
    final l = Localizer.instance;
    if (storage.followedTeams.isEmpty) {
      return _buildEmptyState(
        icon: Icons.shield,
        message: l.t('following.no_teams'),
        description: l.t('following.search_teams'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 1,
      itemBuilder: (context, _) {
        return GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            children: storage.followedTeams.asMap().entries.map((entry) {
              final index = entry.key;
              final team = entry.value;
              final isLast = index == storage.followedTeams.length - 1;

              return Column(
                children: [
                  _buildTeamRow(team, storage),
                  if (!isLast) Divider(color: theme.divider, height: 1, indent: 74),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildTeamRow(Map<String, String> team, StorageService storage) {
    final logoURL = team['logoURL'];
    final displayName = team['displayName'] ?? team['name'] ?? 'Unknown';
    final sport = team['sport'] ?? 'soccer';
    final league = team['league'] ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (_isEditing)
            GestureDetector(
              onTap: () {
                if (team['id'] != null) {
                  storage.removeTeam(team['id']!);
                }
              },
              child: Container(
                margin: const EdgeInsets.only(right: 14),
                child: const Icon(Icons.remove_circle, color: AppColors.error, size: 22),
              ),
            ),
          // Team logo
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: logoURL != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedImage(url: logoURL, fit: BoxFit.contain),
                  )
                : const Icon(Icons.shield, color: AppColors.textSecondary, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _getLeagueDisplayName(sport, league),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (!_isEditing)
            const Icon(Icons.chevron_right, color: Colors.white, size: 18),
        ],
      ),
    );
  }

  Widget _buildPlayersTab(StorageService storage, ThemeProvider theme) {
    final l = Localizer.instance;
    if (storage.followedPlayers.isEmpty) {
      return _buildEmptyState(
        icon: Icons.person,
        message: l.t('following.no_players'),
        description: l.t('following.search_players'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 1,
      itemBuilder: (context, _) {
        return GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            children: storage.followedPlayers.asMap().entries.map((entry) {
              final index = entry.key;
              final player = entry.value;
              final isLast = index == storage.followedPlayers.length - 1;

              return Column(
                children: [
                  _buildPlayerRow(player, storage),
                  if (!isLast) Divider(color: theme.divider, height: 1, indent: 74),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildPlayerRow(Map<String, String> player, StorageService storage) {
    final photoURL = player['photoUrl'] ?? player['photoURL'];
    final name = player['name'] ?? 'Unknown';
    final nationality = player['nationality'];
    final team = player['team'] ?? player['teamName'];

    String subtitle = '';
    if (nationality != null && nationality.isNotEmpty) {
      subtitle = nationality;
      if (team != null && team.isNotEmpty) {
        subtitle += ' · $team';
      }
    } else if (team != null && team.isNotEmpty) {
      subtitle = team;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (_isEditing)
            GestureDetector(
              onTap: () {
                if (player['id'] != null) {
                  storage.removePlayer(player['id']!);
                }
              },
              child: Container(
                margin: const EdgeInsets.only(right: 14),
                child: const Icon(Icons.remove_circle, color: AppColors.error, size: 22),
              ),
            ),
          // Player photo
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              shape: BoxShape.circle,
            ),
            child: photoURL != null
                ? ClipOval(child: CachedImage(url: photoURL, fit: BoxFit.cover))
                : Center(
                    child: Text(
                      _getInitials(name),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!_isEditing)
            const Icon(Icons.chevron_right, color: Colors.white, size: 18),
        ],
      ),
    );
  }

  Widget _buildLeaguesTab(StorageService storage, ThemeProvider theme) {
    final l = Localizer.instance;
    if (storage.followedLeagues.isEmpty) {
      return _buildEmptyState(
        icon: Icons.emoji_events,
        message: l.t('following.no_leagues'),
        description: l.t('following.search_leagues'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 1,
      itemBuilder: (context, _) {
        return GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            children: storage.followedLeagues.asMap().entries.map((entry) {
              final index = entry.key;
              final leagueKey = entry.value;
              final isLast = index == storage.followedLeagues.length - 1;

              return Column(
                children: [
                  _buildLeagueRow(leagueKey, storage),
                  if (!isLast) Divider(color: theme.divider, height: 1, indent: 74),
                ],
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildLeagueRow(String leagueKey, StorageService storage) {
    final parts = leagueKey.split('/');
    final sport = parts.isNotEmpty ? parts[0] : '';
    final league = parts.length > 1 ? parts[1] : '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (_isEditing)
            GestureDetector(
              onTap: () => storage.unfollowLeague(leagueKey),
              child: Container(
                margin: const EdgeInsets.only(right: 14),
                child: const Icon(Icons.remove_circle, color: AppColors.error, size: 22),
              ),
            ),
          // League logo placeholder
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.emoji_events, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _getLeagueDisplayName(sport, league),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sport.isNotEmpty ? sport[0].toUpperCase() + sport.substring(1) : '',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (!_isEditing)
            const Icon(Icons.chevron_right, color: Colors.white, size: 18),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String message,
    required String description,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 50, color: AppColors.textSecondary.withValues(alpha: 0.4)),
          const SizedBox(height: 20),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () {
              // Navigate to search
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.search, color: Colors.black, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    Localizer.instance.t('search.title'),
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : name.length).toUpperCase();
  }

  String _getLeagueDisplayName(String sport, String league) {
    // Map league codes to display names
    const leagueNames = {
      'eng.1': 'Premier League',
      'esp.1': 'La Liga',
      'ger.1': 'Bundesliga',
      'ita.1': 'Serie A',
      'fra.1': 'Ligue 1',
      'usa.1': 'MLS',
      'uefa.champions': 'Champions League',
      'uefa.europa': 'Europa League',
    };
    return leagueNames[league] ?? league;
  }
}

// MARK: - Notifications Settings View

class NotificationsSettingsView extends StatelessWidget {
  const NotificationsSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              _buildHeader(context, l.t('notif.title')),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // General Section
                      _buildSectionHeader(l.t('notif.general')),
                      const SizedBox(height: 8),
                      GlassBackground(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _buildToggleRow(
                              title: storage.notificationsEnabled ? l.t('notif.enabled') : l.t('notif.disabled'),
                              value: storage.notificationsEnabled,
                              onChanged: (v) => storage.setNotificationsEnabled(v),
                            ),
                            Divider(color: theme.divider, height: 1),
                            _buildToggleRow(
                              title: l.t('notif.delay'),
                              subtitle: l.t('notif.delay_sub'),
                              value: storage.delayNotifications,
                              onChanged: (v) => storage.setDelayNotifications(v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Notifications Section
                      _buildSectionHeader(l.t('notif.notifications')),
                      const SizedBox(height: 8),
                      GlassBackground(
                        padding: EdgeInsets.zero,
                        child: _buildNavigationRow(
                          title: l.t('notif.by_type'),
                          subtitle: l.t('notif.by_type_sub'),
                          onTap: () => _showNotificationsByType(context),
                        ),
                      ),
                      const SizedBox(height: 16),
                      GlassBackground(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _buildNavigationRow(
                              title: l.t('notif.teams'),
                              subtitle: _getTeamsSubtitle(storage, l),
                              onTap: () => _showTeamsNotifications(context),
                            ),
                            Divider(color: theme.divider, height: 1),
                            _buildNavigationRow(
                              title: l.t('notif.competitions'),
                              subtitle: _getLeaguesSubtitle(storage, l),
                              onTap: () => _showLeaguesNotifications(context),
                            ),
                            Divider(color: theme.divider, height: 1),
                            _buildNavigationRow(
                              title: l.t('notif.players'),
                              subtitle: _getPlayersSubtitle(storage, l),
                              onTap: () => _showPlayersNotifications(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Advanced Section
                      _buildSectionHeader(l.t('notif.advanced')),
                      const SizedBox(height: 8),
                      GlassBackground(
                        padding: EdgeInsets.zero,
                        child: GestureDetector(
                          onTap: () => storage.setNotificationsEnabled(false),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                l.t('notif.disable_all'),
                                style: const TextStyle(
                                  color: AppColors.error,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getTeamsSubtitle(StorageService storage, Localizer l) {
    final enabledTeams = storage.followedTeams.where((team) {
      final id = team['id'];
      return id != null && storage.isTeamNotificationEnabled(id);
    }).toList();
    if (enabledTeams.isEmpty) return l.t('common.none');
    final names = enabledTeams.map((t) => t['displayName'] ?? t['name'] ?? '').take(2).toList();
    return names.join(', ') + (enabledTeams.length > 2 ? '...' : '');
  }

  String _getLeaguesSubtitle(StorageService storage, Localizer l) {
    if (storage.notificationLeagues.isEmpty) return l.t('common.none');
    return storage.notificationLeagues.take(2).join(', ') +
        (storage.notificationLeagues.length > 2 ? '...' : '');
  }

  String _getPlayersSubtitle(StorageService storage, Localizer l) {
    final enabledPlayers = storage.followedPlayers.where((player) {
      final id = player['id'];
      return id != null && storage.isPlayerNotificationEnabled(id);
    }).toList();
    if (enabledPlayers.isEmpty) return l.t('common.none');
    final names = enabledPlayers.map((p) => p['name'] ?? '').take(2).toList();
    return names.join(', ') + (enabledPlayers.length > 2 ? '...' : '');
  }

  void _showNotificationsByType(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const NotificationsByTypeSheet(),
    );
  }

  void _showTeamsNotifications(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TeamsNotificationsView()),
    );
  }

  void _showLeaguesNotifications(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LeaguesNotificationsView()),
    );
  }

  void _showPlayersNotifications(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PlayersNotificationsView()),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildToggleRow({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: subtitle == null ? 12 : 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationRow({
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: subtitle == null ? 14 : 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      maxLines: 2,
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }
}

// MARK: - Notifications By Type Sheet

class NotificationsByTypeSheet extends StatelessWidget {
  const NotificationsByTypeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        gradient: theme.pageGradient,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 8),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.t('notif.by_type_title'),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    Icons.cancel,
                    color: AppColors.textSecondary,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GlassBackground(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _buildToggle(context, l.t('notif.kickoff'), l.t('notif.kickoff_sub'), storage.notifyKickOff,
                        (v) => storage.setNotifyKickOff(v)),
                    Divider(color: theme.divider, height: 1),
                    _buildToggle(context, l.t('notif.reminder'), l.t('notif.reminder_sub'),
                        storage.notifyMatchReminder, (v) => storage.setNotifyMatchReminder(v)),
                    Divider(color: theme.divider, height: 1),
                    _buildToggle(context, l.t('notif.goals'), l.t('notif.goals_sub'), storage.notifyGoals,
                        (v) => storage.setNotifyGoals(v)),
                    Divider(color: theme.divider, height: 1),
                    _buildToggle(context, l.t('notif.red_cards'), l.t('notif.red_cards_sub'), storage.notifyRedCards,
                        (v) => storage.setNotifyRedCards(v)),
                    Divider(color: theme.divider, height: 1),
                    _buildToggle(context, l.t('notif.half_time'), l.t('notif.half_time_sub'), storage.notifyHalfTime,
                        (v) => storage.setNotifyHalfTime(v)),
                    Divider(color: theme.divider, height: 1),
                    _buildToggle(context, l.t('notif.full_time'), l.t('notif.full_time_sub'), storage.notifyFullTime,
                        (v) => storage.setNotifyFullTime(v)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggle(BuildContext context, String title, String subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 16)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }
}

// MARK: - Teams Notifications View

class TeamsNotificationsView extends StatelessWidget {
  const TeamsNotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, l.t('notif.teams')),
              Expanded(
                child: storage.followedTeams.isEmpty
                    ? _buildEmptyState(Icons.people, l.t('notif.no_teams'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: 1,
                        itemBuilder: (context, _) {
                          return GlassBackground(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: storage.followedTeams.asMap().entries.map((entry) {
                                final index = entry.key;
                                final team = entry.value;
                                final isLast = index == storage.followedTeams.length - 1;
                                final teamId = team['id'] ?? '';

                                return Column(
                                  children: [
                                    _buildTeamToggle(team, storage, teamId),
                                    if (!isLast)
                                      Divider(color: theme.divider, height: 1, indent: 70),
                                  ],
                                );
                              }).toList(),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamToggle(Map<String, String> team, StorageService storage, String teamId) {
    final logoURL = team['logoURL'];
    final displayName = team['displayName'] ?? team['name'] ?? 'Unknown';
    final isEnabled = storage.isTeamNotificationEnabled(teamId);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: logoURL != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedImage(url: logoURL, fit: BoxFit.contain),
                  )
                : Center(
                    child: Text(
                      displayName.substring(0, 2).toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              displayName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: isEnabled,
            onChanged: (v) {
              if (v) {
                storage.enableTeamNotification(teamId);
              } else {
                storage.disableTeamNotification(teamId);
              }
            },
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: - Leagues Notifications View

class LeaguesNotificationsView extends StatelessWidget {
  const LeaguesNotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, l.t('notif.competitions')),
              Expanded(
                child: storage.followedLeagues.isEmpty
                    ? _buildEmptyState(Icons.emoji_events, l.t('notif.no_competitions'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: 1,
                        itemBuilder: (context, _) {
                          return GlassBackground(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: storage.followedLeagues.asMap().entries.map((entry) {
                                final index = entry.key;
                                final leagueKey = entry.value;
                                final isLast = index == storage.followedLeagues.length - 1;

                                return Column(
                                  children: [
                                    _buildLeagueToggle(leagueKey, storage),
                                    if (!isLast)
                                      Divider(color: theme.divider, height: 1, indent: 70),
                                  ],
                                );
                              }).toList(),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeagueToggle(String leagueKey, StorageService storage) {
    final parts = leagueKey.split('/');
    final league = parts.length > 1 ? parts[1] : leagueKey;
    final isEnabled = storage.isLeagueNotificationEnabled(leagueKey);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.emoji_events, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _getLeagueDisplayName(league),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: isEnabled,
            onChanged: (v) {
              if (v) {
                storage.enableLeagueNotification(leagueKey);
              } else {
                storage.disableLeagueNotification(leagueKey);
              }
            },
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }

  String _getLeagueDisplayName(String league) {
    const leagueNames = {
      'eng.1': 'Premier League',
      'esp.1': 'La Liga',
      'ger.1': 'Bundesliga',
      'ita.1': 'Serie A',
      'fra.1': 'Ligue 1',
      'usa.1': 'MLS',
      'uefa.champions': 'Champions League',
      'uefa.europa': 'Europa League',
    };
    return leagueNames[league] ?? league;
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: - Players Notifications View

class PlayersNotificationsView extends StatelessWidget {
  const PlayersNotificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, l.t('notif.players')),
              Expanded(
                child: storage.followedPlayers.isEmpty
                    ? _buildEmptyState(Icons.person, l.t('notif.no_players'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: 1,
                        itemBuilder: (context, _) {
                          return GlassBackground(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: storage.followedPlayers.asMap().entries.map((entry) {
                                final index = entry.key;
                                final player = entry.value;
                                final isLast = index == storage.followedPlayers.length - 1;
                                final playerId = player['id'] ?? '';

                                return Column(
                                  children: [
                                    _buildPlayerToggle(player, storage, playerId),
                                    if (!isLast)
                                      Divider(color: theme.divider, height: 1, indent: 70),
                                  ],
                                );
                              }).toList(),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerToggle(Map<String, String> player, StorageService storage, String playerId) {
    final photoURL = player['photoUrl'] ?? player['photoURL'];
    final name = player['name'] ?? 'Unknown';
    final isEnabled = storage.isPlayerNotificationEnabled(playerId);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.navySurfaceLight,
              shape: BoxShape.circle,
            ),
            child: photoURL != null
                ? ClipOval(child: CachedImage(url: photoURL, fit: BoxFit.cover))
                : Center(
                    child: Text(
                      _getInitials(name),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(
            value: isEnabled,
            onChanged: (v) {
              if (v) {
                storage.enablePlayerNotification(playerId);
              } else {
                storage.disablePlayerNotification(playerId);
              }
            },
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : name.length).toUpperCase();
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: - Live Activities Settings View

class LiveActivitiesSettingsView extends StatelessWidget {
  const LiveActivitiesSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final theme = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: theme.pageGradient),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, l.t('live.title')),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Main toggle card
                      GlassBackground(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l.t('live.toggle'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        l.t('live.toggle_sub'),
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: storage.liveActivitiesEnabled,
                                  onChanged: (v) => storage.setLiveActivitiesEnabled(v),
                                  activeTrackColor: AppColors.primary,
                                  activeThumbColor: Colors.white,
                                ),
                              ],
                            ),
                            if (storage.liveActivitiesEnabled) ...[
                              const SizedBox(height: 12),
                              Divider(color: theme.divider, height: 1),
                              const SizedBox(height: 12),
                              // Preview
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.navySurfaceLight.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    // Home team
                                    Column(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: AppColors.navySurfaceLight,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'HOM',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    // Score
                                    Row(
                                      children: [
                                        const Text(
                                          '2',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 24,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '-',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 20,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          '1',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 24,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    // Away team
                                    Column(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: AppColors.navySurfaceLight,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'AWY',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Spacer(),
                                    // Time
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: const BoxDecoration(
                                                color: AppColors.liveRed,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              l.t('live.preview_live'),
                                              style: const TextStyle(
                                                color: AppColors.liveRed,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          "67'",
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Info section
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          l.t('live.about'),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GlassBackground(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _buildInfoRow(
                              icon: Icons.phone_iphone,
                              title: l.t('live.lock_screen'),
                              description: l.t('live.lock_screen_sub'),
                            ),
                            Divider(color: theme.divider, height: 1, indent: 54),
                            _buildInfoRow(
                              icon: Icons.circle_outlined,
                              title: l.t('live.dynamic_island'),
                              description: l.t('live.dynamic_island_sub'),
                            ),
                            Divider(color: theme.divider, height: 1, indent: 54),
                            _buildInfoRow(
                              icon: Icons.notifications_active,
                              title: l.t('live.goal_alerts'),
                              description: l.t('live.goal_alerts_sub'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: - Themes Settings View

class ThemesSettingsView extends StatelessWidget {
  const ThemesSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final themeProvider = context.watch<ThemeProvider>();
    final l = Localizer.instance;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: themeProvider.pageGradient),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, l.t('themes.title')),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          l.t('themes.app_themes').toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      GlassBackground(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: AppThemeType.values.map((theme) {
                            final isSelected = themeProvider.currentTheme == theme;
                            return GestureDetector(
                              onTap: () {
                                themeProvider.setTheme(theme);
                                storage.setTheme(theme.name);
                              },
                              child: Column(
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Container(
                                        width: 80,
                                        height: 80,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [theme.gradientTop, theme.gradientBottom],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isSelected ? AppColors.primary : Colors.transparent,
                                            width: 3,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        Positioned(
                                          right: -3,
                                          bottom: -3,
                                          child: Container(
                                            width: 26,
                                            height: 26,
                                            decoration: const BoxDecoration(
                                              color: AppColors.primary,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.check,
                                              color: Colors.black,
                                              size: 16,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    theme.displayName.replaceAll(l.t('themes.default_suffix'), ''),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary, size: 20),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
