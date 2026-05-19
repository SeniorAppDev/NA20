import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../services/localizer.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/utils/extensions.dart';
import '../../models/game.dart';
import '../../services/espn_api_service.dart';
import '../../services/storage_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/follow_button.dart';
import '../league_detail/league_detail_view.dart';
import '../match_detail/match_detail_view.dart';
import '../team_detail/team_detail_view.dart';

class CalendarView extends StatefulWidget {
  const CalendarView({super.key});

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  DateTime _selectedDate = DateTime.now();
  List<Game> _games = [];
  Map<String, String> _leagueLogos = {};
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();
  double _scrollOffset = 0;
  Timer? _liveRefreshTimer; // 30-second refresh timer for live matches

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadGames();
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _startLiveRefreshTimerIfNeeded() {
    final hasLiveMatches = _games.any((g) => g.isLive);

    if (hasLiveMatches && _liveRefreshTimer == null) {
      // Start 30-second refresh timer (matching Swift app behavior)
      _liveRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) _refreshLiveScores();
      });
    } else if (!hasLiveMatches && _liveRefreshTimer != null) {
      _liveRefreshTimer?.cancel();
      _liveRefreshTimer = null;
    }
  }

  Future<void> _refreshLiveScores() async {
    // Silently refresh games without showing loading indicator
    final games = await ESPNAPIService.instance.getGamesForDate(_selectedDate);

    if (mounted) {
      final logos = <String, String>{};
      for (final game in games) {
        final key = '${game.sport}/${game.league}';
        if (game.leagueLogoURL != null && !logos.containsKey(key)) {
          logos[key] = game.leagueLogoURL!;
        }
      }

      setState(() {
        _games = games;
        _leagueLogos = logos;
      });

      // Check if we should continue the timer
      _startLiveRefreshTimerIfNeeded();
    }
  }

  void _onScroll() {
    setState(() => _scrollOffset = _scrollController.offset);
  }

  Future<void> _loadGames() async {
    setState(() {
      _isLoading = true;
      _games = [];
      _leagueLogos = {};
    });

    final games = await ESPNAPIService.instance.getGamesForDate(_selectedDate);

    // Extract league logos from games
    final logos = <String, String>{};
    for (final game in games) {
      final key = '${game.sport}/${game.league}';
      if (game.leagueLogoURL != null && !logos.containsKey(key)) {
        logos[key] = game.leagueLogoURL!;
      }
    }

    if (mounted) {
      setState(() {
        _games = games;
        _leagueLogos = logos;
        _isLoading = false;
      });
      // Start live refresh timer if there are live matches
      _startLiveRefreshTimerIfNeeded();
    }
  }

  // Week dates: -3 to +3 days from today
  List<DateTime> get _weekDates {
    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);
    return List.generate(7, (i) => startOfToday.add(Duration(days: i - 3)));
  }

  int get _liveCount => _games.where((g) => g.isLive).length;

  String get _monthTitle => DateFormat('MMMM', Localizer.instance.lang).format(_selectedDate);

  // Group games by league
  List<_LeagueGroup> get _groupedGames {
    final grouped = <String, List<Game>>{};
    for (final game in _games) {
      final key = '${game.sport}/${game.league}';
      grouped.putIfAbsent(key, () => []).add(game);
    }

    final groups = grouped.entries.map((entry) {
      final games = entry.value..sort((a, b) => a.date.compareTo(b.date));
      return _LeagueGroup(
        leagueKey: entry.key,
        leagueName: games.first.leagueName,
        logoURL: _leagueLogos[entry.key],
        games: games,
        sport: games.first.sport,
        league: games.first.league,
      );
    }).toList();

    groups.sort((a, b) => a.leagueKey.compareTo(b.leagueKey));
    return groups;
  }

  String _shortDayLetter(DateTime date) {
    final lang = Localizer.instance.lang;
    return DateFormat('EE', lang).format(date).substring(0, 2);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Games list (scrollable content)
          Column(
            children: [
              // Space for header
              const SizedBox(height: 160),
              // Games list
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                    : _games.isEmpty
                        ? _buildEmptyView()
                        : RefreshIndicator(
                            onRefresh: _loadGames,
                            color: AppColors.primary,
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.only(top: 8, bottom: 140),
                              itemCount: _groupedGames.length,
                              itemBuilder: (context, index) => _buildLeagueSection(_groupedGames[index]),
                            ),
                          ),
              ),
            ],
          ),
          // Sticky header
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Month title
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Text(
                    _monthTitle,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                // Week date picker
                _buildWeekDatePicker(),
                const SizedBox(height: 12),
                // Chips row
                _buildChipsRow(),
                const SizedBox(height: 8),
                // Gradient fade - only visible when scrolling
                AnimatedOpacity(
                  opacity: _scrollOffset > 5 ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.navyDark,
                          AppColors.navyDark.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekDatePicker() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: _weekDates.map((date) {
          final isSelected = _isSameDay(date, _selectedDate);
          final isToday = _isSameDay(date, DateTime.now());

          return GestureDetector(
            onTap: () {
              setState(() => _selectedDate = date);
              _loadGames();
            },
            child: Container(
              width: 44,
              margin: const EdgeInsets.only(right: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Day letter (Su, M, Tu, etc.)
                  Text(
                    _shortDayLetter(date),
                    style: TextStyle(
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Day number with circle
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? AppColors.primary : Colors.transparent,
                      border: isToday && !isSelected
                          ? Border.all(color: AppColors.primary, width: 1.5)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${date.day}',
                      style: TextStyle(
                        color: isSelected ? AppColors.black : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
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

  Widget _buildChipsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (_liveCount > 0) ...[
            GlassBackground(
              borderRadius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.liveRed,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${Localizer.instance.t('calendar.live')} $_liveCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          GlassBackground(
            borderRadius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              '${_games.length} ${Localizer.instance.t('calendar.matches')}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sports_soccer,
            size: 32,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 8),
          Text(
            Localizer.instance.t('calendar.no_matches'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeagueSection(_LeagueGroup group) {
    final storage = context.watch<StorageService>();
    final isFollowed = storage.isLeagueFollowed(group.leagueKey);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: GlassBackground(
        borderRadius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // League header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  // League name - tappable to navigate
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _navigateToLeague(group),
                      child: Row(
                        children: [
                          if (group.logoURL != null)
                            TeamLogo(url: group.logoURL, size: 22)
                          else
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: AppColors.navySurfaceLight,
                                shape: BoxShape.circle,
                              ),
                            ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              group.leagueName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Follow button
                  FollowButton(
                    isFollowing: isFollowed,
                    onPressed: () {
                      if (isFollowed) {
                        storage.unfollowLeague(group.leagueKey);
                      } else {
                        storage.followLeague(group.leagueKey);
                      }
                    },
                  ),
                ],
              ),
            ),
            // Match rows
            ...group.games.asMap().entries.map((entry) {
              final index = entry.key;
              final game = entry.value;
              return Column(
                children: [
                  if (index > 0)
                    Divider(
                      color: AppColors.navyDivider,
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                    ),
                  _MatchRow(
                    game: game,
                    onTap: () => _navigateToMatch(game),
                    onLongPress: () => _showMatchSheet(game),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  void _navigateToLeague(_LeagueGroup group) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LeagueDetailView(
          sport: group.sport,
          league: group.league,
          name: group.leagueName,
          logoURL: group.logoURL,
        ),
      ),
    );
  }

  void _navigateToMatch(Game game) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MatchDetailView(game: game),
      ),
    );
  }

  void _showMatchSheet(Game game) {
    final navigator = Navigator.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => _MatchDetailSheet(
        game: game,
        onNavigateToTeam: (teamId, teamName) {
          Navigator.pop(sheetContext);
          Future.delayed(const Duration(milliseconds: 350), () {
            navigator.push(
              MaterialPageRoute(
                builder: (_) => TeamDetailView(
                  sport: game.sport,
                  league: game.league,
                  teamId: '${game.sport}-${game.league}-$teamId',
                  teamName: teamName,
                ),
              ),
            );
          });
        },
      ),
    );
  }
}

class _LeagueGroup {
  final String leagueKey;
  final String leagueName;
  final String? logoURL;
  final List<Game> games;
  final String sport;
  final String league;

  _LeagueGroup({
    required this.leagueKey,
    required this.leagueName,
    this.logoURL,
    required this.games,
    required this.sport,
    required this.league,
  });
}

class _MatchRow extends StatelessWidget {
  final Game game;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _MatchRow({
    required this.game,
    required this.onTap,
    required this.onLongPress,
  });

  // Status column width based on game state
  double get _statusWidth {
    if (game.isFinal) return 32;
    return 68;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Time / Status column
            SizedBox(
              width: _statusWidth,
              child: _buildStatus(),
            ),
            const SizedBox(width: 10),
            // Teams stacked
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CalendarTeamRow(team: game.homeTeam, isScheduled: game.isScheduled),
                  const SizedBox(height: 6),
                  _CalendarTeamRow(team: game.awayTeam, isScheduled: game.isScheduled),
                ],
              ),
            ),
            // 3-dot menu for non-final matches
            if (!game.isFinal)
              _MatchMenuButton(game: game),
          ],
        ),
      ),
    );
  }

  Widget _buildStatus() {
    if (game.isLive) {
      return Text(
        game.statusDetail,
        style: const TextStyle(
          color: AppColors.liveRed,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
    } else if (game.isFinal) {
      return Text(
        Localizer.instance.t('common.ft'),
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    } else {
      return Text(
        game.date.formattedTime,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      );
    }
  }
}

class _CalendarTeamRow extends StatelessWidget {
  final GameTeam team;
  final bool isScheduled;

  const _CalendarTeamRow({
    required this.team,
    required this.isScheduled,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TeamLogo(url: team.logoURL, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            team.name,
            style: TextStyle(
              color: team.isWinner ? Colors.white : (isScheduled ? Colors.white : AppColors.textSecondary),
              fontSize: 13,
              fontWeight: team.isWinner ? FontWeight.w600 : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (!isScheduled && team.score != null)
          Text(
            team.score!,
            style: TextStyle(
              color: team.isWinner ? Colors.white : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: team.isWinner ? FontWeight.bold : FontWeight.normal,
            ),
          ),
      ],
    );
  }
}

class _MatchMenuButton extends StatelessWidget {
  final Game game;

  const _MatchMenuButton({required this.game});

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final isEnabled = storage.isMatchNotificationEnabled(game.id);

    return PopupMenuButton<String>(
      icon: Icon(
        Icons.more_vert,
        size: 20,
        color: AppColors.textSecondary,
      ),
      color: AppColors.navyDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (value) {
        if (value == 'notification') {
          if (isEnabled) {
            storage.disableMatchNotification(game.id);
          } else {
            storage.enableMatchNotification(game.id);
          }
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'notification',
          child: Row(
            children: [
              Icon(
                isEnabled ? Icons.notifications_off : Icons.notifications,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Text(
                isEnabled ? Localizer.instance.t('calendar.disable_notif') : Localizer.instance.t('calendar.enable_notif'),
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Match Detail Bottom Sheet
class _MatchDetailSheet extends StatelessWidget {
  final Game game;
  final Function(String teamId, String teamName) onNavigateToTeam;

  const _MatchDetailSheet({
    required this.game,
    required this.onNavigateToTeam,
  });

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();
    final isNotificationEnabled = storage.isMatchNotificationEnabled(game.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.navyDark,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.only(top: 8),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag indicator
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.textSecondary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // League name
            if (game.leagueName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (game.leagueLogoURL != null) ...[
                      TeamLogo(url: game.leagueLogoURL, size: 18),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      game.leagueName,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            // Match card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GlassBackground(
                borderRadius: 16,
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Teams row
                    Row(
                      children: [
                        // Home team - tappable
                        Expanded(
                          child: GestureDetector(
                            onTap: () => onNavigateToTeam(game.homeTeam.id, game.homeTeam.name),
                            child: Column(
                              children: [
                                TeamLogo(url: game.homeTeam.logoURL, size: 48),
                                const SizedBox(height: 8),
                                Text(
                                  game.homeTeam.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Score or VS
                        SizedBox(
                          width: 90,
                          child: Column(
                            children: [
                              if (game.isScheduled)
                                Text(
                                  Localizer.instance.t('common.vs'),
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              else
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      game.homeTeam.score ?? '0',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 8),
                                      child: Text(
                                        '-',
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      game.awayTeam.score ?? '0',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              if (game.isLive) ...[
                                const SizedBox(height: 4),
                                Text(
                                  game.statusDetail,
                                  style: const TextStyle(
                                    color: AppColors.liveRed,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Away team - tappable
                        Expanded(
                          child: GestureDetector(
                            onTap: () => onNavigateToTeam(game.awayTeam.id, game.awayTeam.name),
                            child: Column(
                              children: [
                                TeamLogo(url: game.awayTeam.logoURL, size: 48),
                                const SizedBox(height: 8),
                                Text(
                                  game.awayTeam.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Match time for scheduled
                    if (game.isScheduled) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.access_time,
                            size: 14,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            DateFormat('EEE, MMM d • HH:mm', Localizer.instance.lang).format(game.date),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                    // Live indicator
                    if (game.isLive) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.liveRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${Localizer.instance.t('calendar.live')} — ${game.statusDetail}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Notification button for scheduled/live matches
            if (game.isScheduled || game.isLive) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GestureDetector(
                  onTap: () {
                    if (isNotificationEnabled) {
                      storage.disableMatchNotification(game.id);
                    } else {
                      storage.enableMatchNotification(game.id);
                    }
                  },
                  child: GlassBackground(
                    borderRadius: 12,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isNotificationEnabled ? Icons.notifications_active : Icons.notifications_outlined,
                          size: 18,
                          color: isNotificationEnabled ? AppColors.primary : Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isNotificationEnabled ? Localizer.instance.t('calendar.notif_enabled') : Localizer.instance.t('calendar.enable_notif'),
                          style: TextStyle(
                            color: isNotificationEnabled ? AppColors.primary : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
