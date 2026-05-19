import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/game.dart';
import '../../models/standing.dart';
import '../../models/article.dart';
import '../../models/sport_league.dart';
import '../../models/league_leader.dart';
import '../../services/storage_service.dart';
import '../../services/espn_api_service.dart';
import '../../services/the_sports_db_service.dart';
import '../../services/fotmob_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/news_detail_sheet.dart';
import '../../widgets/country_flag.dart';
import '../match_detail/match_detail_view.dart';
import '../team_detail/team_detail_view.dart';
import '../player_detail/player_detail_view.dart';
import '../main_tab_view.dart';

enum LeagueTab { summary, table, matches, playerStats, media }

class LeagueDetailView extends StatefulWidget {
  final String sport;
  final String league;
  final String name;
  final String? logoURL;

  const LeagueDetailView({
    super.key,
    required this.sport,
    required this.league,
    required this.name,
    this.logoURL,
  });

  @override
  State<LeagueDetailView> createState() => _LeagueDetailViewState();
}

class _LeagueDetailViewState extends State<LeagueDetailView> {
  final _espnApi = ESPNAPIService.instance;
  final _sportsDbService = TheSportsDBService.instance;
  final _fotMobService = FotMobService.instance;
  final _scrollController = ScrollController();

  LeagueTab _selectedTab = LeagueTab.summary;
  bool _isLoading = true;
  double _scrollOffset = 0;

  List<StandingEntry> _standings = [];
  List<Game> _games = [];
  List<Article> _articles = [];
  String _leagueCountry = '';

  // League images from TheSportsDB
  LeagueImages? _leagueImages;

  // Top scorers and assists
  List<LeagueLeader> _topScorers = [];
  List<LeagueLeader> _topAssists = [];
  String _selectedStatType = 'Goals';
  bool _isLoadingStats = true;

  static const double _fullBannerHeight = 260;
  static const double _minBarHeight = 70;

  SportLeague? get _sportLeague {
    return SupportedLeagues.all.firstWhere(
      (l) => l.sport == widget.sport && l.league == widget.league,
      orElse: () => SupportedLeagues.epl,
    );
  }

  String get _leagueKey => '${widget.sport}/${widget.league}';

  double get _collapseProgress {
    final travel = _fullBannerHeight - _minBarHeight;
    if (travel <= 0) return 0;
    return (_scrollOffset / travel).clamp(0.0, 1.0);
  }

  Game? get _latestMatch {
    // First check for live games
    final liveGames = _games.where((g) => g.isLive).toList();
    if (liveGames.isNotEmpty) return liveGames.first;

    // Then check for next scheduled game
    final now = DateTime.now();
    final upcomingGames = _games
        .where((g) => g.isScheduled && g.date.isAfter(now))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return upcomingGames.isNotEmpty ? upcomingGames.first : null;
  }

  String? get _bannerImageURL {
    // Prefer fanart from TheSportsDB
    if (_leagueImages?.bestBanner != null) {
      return _leagueImages!.bestBanner;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    setState(() => _scrollOffset = _scrollController.offset.clamp(0, double.infinity));
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final league = _sportLeague;
    if (league == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      // Load all data in parallel
      final results = await Future.wait([
        _espnApi.getStandings(league),
        _espnApi.getNews(league),
        _espnApi.getLeagueLeaders(league),
      ]);

      if (mounted) {
        final leaders = results[2] as Map<String, List<LeagueLeader>>;
        setState(() {
          _standings = results[0] as List<StandingEntry>;
          _articles = results[1] as List<Article>;
          _topScorers = leaders['scorers'] ?? [];
          _topAssists = leaders['assists'] ?? [];
        });
      }

      // Always load FotMob stats (ESPN often returns empty for many leagues)
      _loadFotMobStats();

      // Load league country
      _loadLeagueCountry();

      // Load league images from TheSportsDB
      _loadLeagueImages();

      // Load extended date range for matches (past 30 days + future 30 days)
      _loadExtendedMatches();

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadFotMobStats() async {
    try {
      // Load scorers and assists from FotMob
      // Use widget.name (display name like "Brasileirão") for dynamic FotMob search
      final results = await Future.wait([
        _fotMobService.getLeagueTopScorers(widget.name),
        _fotMobService.getLeagueTopAssists(widget.name),
      ]);

      final fotMobScorers = results[0];
      final fotMobAssists = results[1];

      if (mounted) {
        setState(() {
          _isLoadingStats = false;
          // Convert FotMob LeaguePlayer to our LeagueLeader model
          if (fotMobScorers.isNotEmpty) {
            _topScorers = fotMobScorers.map((p) => LeagueLeader(
              id: p.playerId.toString(),
              athleteName: p.playerName,
              athletePhotoURL: p.playerImageURL,
              teamName: p.teamName,
              teamLogoURL: p.teamLogoURL,
              value: p.value,
            )).toList();
          }
          if (fotMobAssists.isNotEmpty) {
            _topAssists = fotMobAssists.map((p) => LeagueLeader(
              id: p.playerId.toString(),
              athleteName: p.playerName,
              athletePhotoURL: p.playerImageURL,
              teamName: p.teamName,
              teamLogoURL: p.teamLogoURL,
              value: p.value,
            )).toList();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingStats = false);
      }
    }
  }

  Future<void> _loadExtendedMatches() async {
    final league = _sportLeague;
    if (league == null) return;

    try {
      final now = DateTime.now();
      final pastDate = now.subtract(const Duration(days: 30));
      final futureDate = now.add(const Duration(days: 30));

      // Format date range for ESPN API
      String formatDate(DateTime d) =>
          '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
      final dateRange = '${formatDate(pastDate)}-${formatDate(futureDate)}';

      // Get scoreboard for the date range
      final data = await _espnApi.getScoreboard(league, date: dateRange);
      final events = data['events'] as List<dynamic>? ?? [];

      // Extract league logo
      String? leagueLogoURL;
      final leagues = data['leagues'] as List<dynamic>?;
      if (leagues != null && leagues.isNotEmpty) {
        final firstLeague = leagues.first as Map<String, dynamic>;
        final logos = firstLeague['logos'] as List<dynamic>?;
        if (logos != null && logos.isNotEmpty) {
          leagueLogoURL = (logos.first as Map<String, dynamic>)['href'] as String?;
        }
      }

      final allGames = <Game>[];
      for (final event in events) {
        final game = Game.fromESPN(
          event as Map<String, dynamic>,
          leagueName: league.displayName,
          leagueLogoURL: leagueLogoURL,
          sport: league.sport,
          league: league.league,
        );
        if (game != null) {
          allGames.add(game);
        }
      }

      allGames.sort((a, b) => a.date.compareTo(b.date));

      if (mounted) {
        setState(() => _games = allGames);
      }
    } catch (_) {}
  }

  Future<void> _loadLeagueImages() async {
    // Dynamically search for league images by name
    final images = await _sportsDbService.searchLeagueImages(widget.name);
    if (mounted && images != null) {
      setState(() => _leagueImages = images);
    }
  }

  void _loadLeagueCountry() {
    // Determine country from league slug
    final leagueSlug = widget.league.toLowerCase();
    String country = '';

    if (leagueSlug.contains('eng') || leagueSlug == 'premier-league') {
      country = 'England';
    } else if (leagueSlug.contains('esp') || leagueSlug == 'laliga') {
      country = 'Spain';
    } else if (leagueSlug.contains('ita') || leagueSlug == 'serie-a') {
      country = 'Italy';
    } else if (leagueSlug.contains('ger') || leagueSlug == 'bundesliga') {
      country = 'Germany';
    } else if (leagueSlug.contains('fra') || leagueSlug == 'ligue-1') {
      country = 'France';
    } else if (leagueSlug.contains('por') || leagueSlug == 'primeira-liga') {
      country = 'Portugal';
    } else if (leagueSlug.contains('ned') || leagueSlug == 'eredivisie') {
      country = 'Netherlands';
    } else if (leagueSlug.contains('mls') || leagueSlug.contains('usa')) {
      country = 'USA';
    }

    if (mounted && country.isNotEmpty) {
      setState(() => _leagueCountry = country);
    }
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final storage = context.watch<StorageService>();
    final isFollowed = storage.isLeagueFollowed(_leagueKey);
    final isNotificationEnabled = storage.isLeagueNotificationEnabled(_leagueKey);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final expandedH = _fullBannerHeight + topPadding;
    final collapsedH = _minBarHeight + topPadding;
    final currentH = expandedH - (expandedH - collapsedH) * _collapseProgress;

    return Scaffold(
      body: Stack(
        children: [
          // Background gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_theme.gradientTop, _theme.gradientBottom],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          // Content
          CustomScrollView(
            controller: _scrollController,
            slivers: [
              // Banner space
              SliverToBoxAdapter(
                child: SizedBox(height: expandedH + 60), // Banner + tab bar
              ),
              // Tab content
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: _buildTabContent(),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 140)),
            ],
          ),
          // Fixed banner
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildBanner(
              topPadding: topPadding,
              currentHeight: currentH,
              isFollowed: isFollowed,
              isNotificationEnabled: isNotificationEnabled,
              storage: storage,
            ),
          ),
          // Fixed tab bar
          Positioned(
            top: currentH,
            left: 0,
            right: 0,
            child: _buildTabBar(),
          ),
          // Bottom navigation bar
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomPadding > 0 ? bottomPadding - 8 : 8,
            child: _buildBottomNavBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner({
    required double topPadding,
    required double currentHeight,
    required bool isFollowed,
    required bool isNotificationEnabled,
    required StorageService storage,
  }) {
    final progress = _collapseProgress;
    final bannerUrl = _bannerImageURL ?? 'https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80';

    return Container(
      height: currentHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _theme.gradientTop,
      ),
      child: Stack(
        children: [
          // Banner image
          Positioned.fill(
            child: Opacity(
              opacity: 1 - progress * 0.5,
              child: CachedImage(
                url: bannerUrl,
                fit: BoxFit.cover,
              ),
            ),
          ),
          // Bottom gradient for text readability
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    _theme.gradientTop.withValues(alpha: 0.7),
                    _theme.gradientTop,
                  ],
                  stops: const [0.0, 0.4, 0.75, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          // League info (fades on scroll)
          Opacity(
            opacity: 1 - progress,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // League logo with white background
                    Container(
                      width: 56,
                      height: 56,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: widget.logoURL != null
                          ? CachedImage(url: widget.logoURL, fit: BoxFit.contain)
                          : const Icon(Icons.emoji_events, color: AppColors.primary, size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (_leagueCountry.isNotEmpty)
                            Row(
                              children: [
                                CountryFlagWidget(country: _leagueCountry, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  _leagueCountry,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Navigation bar
          Positioned(
            top: topPadding,
            left: 0,
            right: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Centered collapsed title
                  Opacity(
                    opacity: progress,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.logoURL != null) ...[
                          Container(
                            width: 24,
                            height: 24,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: CachedImage(url: widget.logoURL, fit: BoxFit.contain),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          widget.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Left and right buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Back button
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  width: 0.5,
                                ),
                              ),
                              child: const Icon(Icons.chevron_left, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                      // Combined favorite + notification buttons in capsule
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                            width: 0.5,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Favorite button
                            GestureDetector(
                              onTap: () {
                                if (isFollowed) {
                                  storage.unfollowLeague(_leagueKey);
                                } else {
                                  storage.followLeague(_leagueKey);
                                }
                              },
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Icon(
                                  isFollowed ? Icons.star : Icons.star_border,
                                  color: isFollowed ? AppColors.primary : Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                            // Divider
                            Container(
                              width: 1,
                              height: 16,
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                            // Notification button
                            GestureDetector(
                              onTap: () {
                                if (isNotificationEnabled) {
                                  storage.disableLeagueNotification(_leagueKey);
                                } else {
                                  storage.enableLeagueNotification(_leagueKey);
                                }
                              },
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Icon(
                                  isNotificationEnabled ? Icons.notifications : Icons.notifications_outlined,
                                  color: isNotificationEnabled ? AppColors.primary : Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: GlassBackground(
        borderRadius: 25,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: LeagueTab.values.map((tab) {
            final isSelected = _selectedTab == tab;
            String label;
            switch (tab) {
              case LeagueTab.summary:
                label = 'Summary';
              case LeagueTab.table:
                label = 'Table';
              case LeagueTab.matches:
                label = 'Matches';
              case LeagueTab.playerStats:
                label = 'Stats';
              case LeagueTab.media:
                label = 'Media';
            }
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  if (_selectedTab != tab) {
                    _scrollController.jumpTo(0);
                  }
                  setState(() => _selectedTab = tab);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary.withValues(alpha: 0.35) : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    if (_isLoading) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }

    switch (_selectedTab) {
      case LeagueTab.summary:
        return _buildSummaryTab();
      case LeagueTab.table:
        return _buildTableTab();
      case LeagueTab.matches:
        return _buildMatchesTab();
      case LeagueTab.playerStats:
        return _buildPlayerStatsTab();
      case LeagueTab.media:
        return _buildMediaTab();
    }
  }

  Widget _buildSummaryTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // Latest match card (live or upcoming)
        if (_latestMatch != null) ...[
          _latestMatch!.isLive
              ? _buildLiveMatchCard(_latestMatch!)
              : _buildNextMatchCard(_latestMatch!),
          const SizedBox(height: 16),
        ],
        // Standings snippet (top 4)
        if (_standings.isNotEmpty) ...[
          _buildStandingsSnippet(),
          const SizedBox(height: 16),
        ],
        // News carousel
        if (_articles.isNotEmpty) ...[
          _buildNewsCarousel(),
          const SizedBox(height: 16),
        ],
        // Top scorers snippet
        if (_topScorers.isNotEmpty) ...[
          _buildTopScorersSnippet(),
        ],
      ]),
    );
  }

  Widget _buildLiveMatchCard(Game game) {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.liveRed.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  if (widget.logoURL != null) ...[
                    CachedImage(url: widget.logoURL, width: 16, height: 16),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    widget.name,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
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
                      const Text(
                        'LIVE',
                        style: TextStyle(
                          color: AppColors.liveRed,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Match content
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  // Home team
                  Expanded(
                    child: Column(
                      children: [
                        TeamLogo(url: game.homeTeam.logoURL, size: 40),
                        const SizedBox(height: 6),
                        Text(
                          game.homeTeam.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // Score
                  Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            game.homeTeam.score ?? '-',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            '-',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            game.awayTeam.score ?? '-',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        game.statusDetail,
                        style: const TextStyle(
                          color: AppColors.liveRed,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  // Away team
                  Expanded(
                    child: Column(
                      children: [
                        TeamLogo(url: game.awayTeam.logoURL, size: 40),
                        const SizedBox(height: 6),
                        Text(
                          game.awayTeam.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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

  Widget _buildNextMatchCard(Game game) {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                if (widget.logoURL != null) ...[
                  CachedImage(url: widget.logoURL, width: 16, height: 16),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.name,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Text(
                  DateFormat('d MMM, HH:mm').format(game.date),
                  style: const TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          // Match content
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                // Home team
                Expanded(
                  child: Column(
                    children: [
                      TeamLogo(url: game.homeTeam.logoURL, size: 40),
                      const SizedBox(height: 6),
                      Text(
                        game.homeTeam.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                // VS and time
                Column(
                  children: [
                    const Text(
                      'VS',
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('HH:mm').format(game.date),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                // Away team
                Expanded(
                  child: Column(
                    children: [
                      TeamLogo(url: game.awayTeam.logoURL, size: 40),
                      const SizedBox(height: 6),
                      Text(
                        game.awayTeam.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Show all matches link
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.textSecondary.withValues(alpha: 0.2)),
              ),
            ),
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = LeagueTab.matches),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    const Text(
                      'Show all matches',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.textTertiary,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandingsSnippet() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                if (widget.logoURL != null) ...[
                  CachedImage(url: widget.logoURL, width: 22, height: 22),
                  const SizedBox(width: 8),
                ],
                Text(
                  widget.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          // Column headers
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const SizedBox(width: 24, child: Text('#', style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
                const SizedBox(width: 8),
                const Expanded(child: Text('Team', style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
                const SizedBox(width: 32, child: Text('M', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
                const SizedBox(width: 36, child: Text('+/-', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
                const SizedBox(width: 36, child: Text('PTS', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Top 4 rows
          ...(_standings.take(4).toList().asMap().entries.map((entry) {
            final index = entry.key;
            final standing = entry.value;
            return _buildStandingRow(standing, index + 1);
          })),
          // Show full table link
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.textSecondary.withValues(alpha: 0.2)),
              ),
            ),
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = LeagueTab.table),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    const Text(
                      'Show full view',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.textTertiary,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStandingRow(StandingEntry entry, int position) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$position',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TeamLogo(url: entry.teamLogoURL, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              entry.teamName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '${entry.gamesPlayed}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              entry.goalDifference >= 0 ? '+${entry.goalDifference}' : '${entry.goalDifference}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${entry.points}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsCarousel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'News',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          height: 230,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _articles.take(8).length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final article = _articles[index];
              return _buildNewsCard(article);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNewsCard(Article article) {
    return GestureDetector(
      onTap: () => showNewsDetailSheet(context, article),
      child: GlassBackground(
        padding: const EdgeInsets.all(10),
        child: SizedBox(
          width: 260,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedImage(
                    url: article.imageURL,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                article.headline,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    article.leagueName,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    article.timeAgo,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopScorersSnippet() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                const Text(
                  'Player Stats',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                const Text(
                  'GOALS',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          // Top 3 scorers
          ...(_topScorers.take(3).toList().asMap().entries.map((entry) {
            final index = entry.key;
            final leader = entry.value;
            return Column(
              children: [
                _buildLeaderRow(leader, index + 1),
                if (index < 2)
                  Divider(
                    height: 1,
                    color: AppColors.textSecondary.withValues(alpha: 0.2),
                    indent: 16,
                  ),
              ],
            );
          })),
          // Full list link
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          GestureDetector(
            onTap: () => setState(() => _selectedTab = LeagueTab.playerStats),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Text(
                    'Full list',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textTertiary,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderRow(LeagueLeader leader, int rank) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlayerDetailView(
            playerName: leader.athleteName,
            playerPhotoURL: leader.athletePhotoURL,
            teamName: leader.teamName,
            teamLogoURL: leader.teamLogoURL,
          ),
        ),
      ),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Rank
            SizedBox(
              width: 28,
              child: Text(
                '$rank',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            // Player photo
            Container(
              width: 36,
              height: 36,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _theme.surfaceLight,
              ),
              child: ClipOval(
                child: leader.athletePhotoURL != null
                    ? CachedImage(url: leader.athletePhotoURL, fit: BoxFit.cover)
                    : const Icon(Icons.person, color: AppColors.textSecondary, size: 20),
              ),
            ),
            const SizedBox(width: 8),
            // Player name and team
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    leader.athleteName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      if (leader.teamLogoURL != null) ...[
                        CachedImage(url: leader.teamLogoURL, width: 14, height: 14),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          leader.teamName,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Value
            SizedBox(
              width: 40,
              child: Text(
                '${leader.value}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerStatsTab() {
    // Show loading indicator while stats are being fetched
    if (_isLoadingStats) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }

    if (_topScorers.isEmpty && _topAssists.isEmpty) {
      return SliverToBoxAdapter(
        child: GlassBackground(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(
                Icons.sports_soccer,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              const Text(
                'No player stats available',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final leaders = _selectedStatType == 'Goals' ? _topScorers : _topAssists;

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // Stat type selector
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: ['Goals', 'Assists'].map((type) {
              final isSelected = _selectedStatType == type;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _selectedStatType = type),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      border: isSelected
                          ? null
                          : Border.all(color: AppColors.textSecondary.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      type,
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        // Leaders list
        GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    const SizedBox(width: 28, child: Text('#', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
                    const Text('PLAYER', style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500)),
                    const Spacer(),
                    SizedBox(
                      width: 60,
                      child: Text(
                        _selectedStatType == 'Goals' ? 'GOALS' : 'ASSISTS',
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
              // Leaders
              ...leaders.asMap().entries.map((entry) {
                final index = entry.key;
                final leader = entry.value;
                return Column(
                  children: [
                    _buildLeaderRow(leader, index + 1),
                    if (index < leaders.length - 1)
                      Divider(
                        height: 1,
                        color: AppColors.textSecondary.withValues(alpha: 0.2),
                        indent: 16,
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildTableTab() {
    if (_standings.isEmpty) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Text('No standings available', style: TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // League header
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              if (widget.logoURL != null) ...[
                CachedImage(url: widget.logoURL, width: 24, height: 24),
                const SizedBox(width: 8),
              ],
              Text(
                widget.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        // Column headers
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              const SizedBox(width: 28, child: Text('#', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
              const SizedBox(width: 6),
              const Expanded(child: Text('Team', style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
              const SizedBox(width: 34, child: Text('M', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
              const SizedBox(width: 38, child: Text('+/-', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
              const SizedBox(width: 40, child: Text('PTS', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
            ],
          ),
        ),
        Divider(height: 16, color: AppColors.textSecondary.withValues(alpha: 0.2)),
        // All standings
        ..._standings.asMap().entries.map((entry) {
          final index = entry.key;
          final standing = entry.value;
          return GestureDetector(
            onTap: () => _navigateToTeam(standing),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${index + 1}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TeamLogo(url: standing.teamLogoURL, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      standing.teamName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${standing.gamesPlayed}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  SizedBox(
                    width: 38,
                    child: Text(
                      standing.goalDifference >= 0 ? '+${standing.goalDifference}' : '${standing.goalDifference}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${standing.points}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ]),
    );
  }

  Widget _buildMatchesTab() {
    if (_games.isEmpty) {
      return SliverToBoxAdapter(
        child: GlassBackground(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(
                Icons.sports_soccer,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              const Text(
                'No matches today',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Group games by date
    final groupedGames = <String, List<Game>>{};
    for (final game in _games) {
      final dateKey = DateFormat('EEE, d MMM y').format(game.date);
      groupedGames.putIfAbsent(dateKey, () => []).add(game);
    }

    final widgets = <Widget>[];
    widgets.add(const SizedBox(height: 8));

    groupedGames.forEach((dateKey, games) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassBackground(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Date header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _theme.surfaceLight.withValues(alpha: 0.5),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                  ),
                  child: Row(
                    children: [
                      Text(
                        dateKey,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // Match rows
                ...games.asMap().entries.map((entry) {
                  final index = entry.key;
                  final game = entry.value;
                  return Column(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => MatchDetailView(game: game),
                        )),
                        behavior: HitTestBehavior.opaque,
                        child: _buildMatchRow(game),
                      ),
                      if (index < games.length - 1)
                        Divider(
                          height: 1,
                          color: AppColors.textSecondary.withValues(alpha: 0.2),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      );
    });

    return SliverList(
      delegate: SliverChildListDelegate(widgets),
    );
  }

  Widget _buildMatchRow(Game game) {
    final statusWidth = game.isFinal ? 32.0 : 68.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          // Status column
          SizedBox(
            width: statusWidth,
            child: game.isLive
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.liveRed,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : game.isFinal
                    ? const Text(
                        'FT',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : Text(
                        DateFormat('HH:mm').format(game.date),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
          ),
          // Score column (for finished/live)
          if (!game.isScheduled) ...[
            SizedBox(
              width: 24,
              child: Column(
                children: [
                  Text(
                    game.homeTeam.score ?? '-',
                    style: TextStyle(
                      color: game.homeTeam.isWinner ? Colors.white : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: game.homeTeam.isWinner ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    game.awayTeam.score ?? '-',
                    style: TextStyle(
                      color: game.awayTeam.isWinner ? Colors.white : AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: game.awayTeam.isWinner ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          // Teams column
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    TeamLogo(url: game.homeTeam.logoURL, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        game.homeTeam.name,
                        style: TextStyle(
                          color: game.homeTeam.isWinner || game.isScheduled ? Colors.white : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: game.homeTeam.isWinner ? FontWeight.w600 : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    TeamLogo(url: game.awayTeam.logoURL, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        game.awayTeam.name,
                        style: TextStyle(
                          color: game.awayTeam.isWinner || game.isScheduled ? Colors.white : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: game.awayTeam.isWinner ? FontWeight.w600 : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMediaTab() {
    if (_articles.isEmpty) {
      return SliverToBoxAdapter(
        child: GlassBackground(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(
                Icons.newspaper,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              const Text(
                'No news available',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0) return const SizedBox(height: 8);
          final article = _articles[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: GestureDetector(
              onTap: () => showNewsDetailSheet(context, article),
              child: GlassBackground(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: CachedImage(
                          url: article.imageURL,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            article.headline,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                article.leagueName,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                article.timeAgo,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        childCount: _articles.length + 1,
      ),
    );
  }

  void _navigateToTeam(StandingEntry entry) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TeamDetailView(
          sport: widget.sport,
          league: widget.league,
          teamId: '${widget.sport}-${widget.league}-${entry.teamId}',
          teamName: entry.teamName,
          teamLogoURL: entry.teamLogoURL,
        ),
      ),
    );
  }

  Widget _buildBottomNavBar() {
    return Row(
      children: [
        // Main nav bar
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                decoration: BoxDecoration(
                  color: _theme.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(child: _buildNavItem(Icons.home_filled, 'Home', 0)),
                    Expanded(child: _buildNavItem(Icons.calendar_today_rounded, 'Calendar', 1)),
                    Expanded(child: _buildNavItem(Icons.newspaper_rounded, 'News', 2)),
                    Expanded(child: _buildNavItem(Icons.settings_rounded, 'Settings', 3)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Search button
        GestureDetector(
          onTap: () => _navigateToMainTab(4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: _theme.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 0.5,
                  ),
                ),
                child: const Icon(
                  Icons.search_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNavItem(IconData icon, String label, int index) {
    return GestureDetector(
      onTap: () => _navigateToMainTab(index),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToMainTab(int index) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MainTabView(initialIndex: index),
      ),
    );
  }
}
