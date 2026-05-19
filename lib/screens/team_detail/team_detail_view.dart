import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../services/localizer.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/game.dart';
import '../../models/standing.dart';
import '../../models/article.dart';
import '../../models/sport_league.dart';
import '../../services/storage_service.dart';
import '../../services/espn_api_service.dart';
import '../../services/the_sports_db_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/news_detail_sheet.dart';
import '../../widgets/country_flag.dart';
import '../match_detail/match_detail_view.dart';
import '../player_detail/player_detail_view.dart';
import '../main_tab_view.dart';

enum TeamTab { summary, table, matches, media, squad }

class TeamDetailView extends StatefulWidget {
  final String sport;
  final String league;
  final String teamId;
  final String teamName;
  final String? teamLogoURL;

  const TeamDetailView({
    super.key,
    required this.sport,
    required this.league,
    required this.teamId,
    this.teamName = '',
    this.teamLogoURL,
  });

  @override
  State<TeamDetailView> createState() => _TeamDetailViewState();
}

class _TeamDetailViewState extends State<TeamDetailView> {
  final _espnApi = ESPNAPIService.instance;
  final _sportsDbService = TheSportsDBService.instance;
  final _scrollController = ScrollController();

  TeamTab _selectedTab = TeamTab.summary;
  bool _isLoading = true;
  double _scrollOffset = 0;
  String _squadSortBy = 'position';

  List<StandingEntry> _standings = [];
  List<Game> _games = [];
  List<Article> _articles = [];
  List<Map<String, dynamic>> _athletes = [];
  Map<String, dynamic>? _teamData;
  TeamImages? _teamImages;
  String? _leagueLogoURL;

  static const double _fullBannerHeight = 260;
  static const double _minBarHeight = 70;

  SportLeague? get _sportLeague {
    return SupportedLeagues.all.firstWhere(
      (l) => l.sport == widget.sport && l.league == widget.league,
      orElse: () => SupportedLeagues.epl,
    );
  }

  String get _rawEspnId {
    final prefix = '${widget.sport}-${widget.league}-';
    if (widget.teamId.startsWith(prefix)) {
      return widget.teamId.substring(prefix.length);
    }
    return widget.teamId;
  }

  /// Composite ID format for storage: sport-league-rawId
  String get _compositeTeamId {
    final prefix = '${widget.sport}-${widget.league}-';
    if (widget.teamId.startsWith(prefix)) {
      return widget.teamId; // Already composite
    }
    return '$prefix${widget.teamId}'; // Build composite
  }

  // Team data can be nested under "team" key or at root level
  Map<String, dynamic>? get _teamInfo {
    final team = _teamData?['team'] as Map<String, dynamic>?;
    return team ?? _teamData;
  }

  String get _displayName => _teamInfo?['displayName'] ?? _teamInfo?['name'] ?? widget.teamName;

  String? get _logoURL {
    // Try ESPN logos first
    final logos = _teamInfo?['logos'] as List?;
    if (logos != null && logos.isNotEmpty) {
      return (logos.first as Map?)? ['href'];
    }
    // Try TheSportsDB badge as fallback
    if (_teamImages?.badge != null) {
      return _teamImages!.badge;
    }
    // Fall back to passed logo
    return widget.teamLogoURL;
  }

  Map<String, dynamic>? get _venue => _teamInfo?['venue'] as Map<String, dynamic>?;

  String? get _venueCountry {
    final address = _venue?['address'] as Map<String, dynamic>?;
    return address?['country'] as String?;
  }

  String? get _venueCity {
    final address = _venue?['address'] as Map<String, dynamic>?;
    return address?['city'] as String? ?? _venue?['city'] as String?;
  }

  double get _collapseProgress {
    final travel = _fullBannerHeight - _minBarHeight;
    if (travel <= 0) return 0;
    return (_scrollOffset / travel).clamp(0.0, 1.0);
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
      final results = await Future.wait([
        _espnApi.getTeamDetail(league, _rawEspnId),
        _espnApi.getStandings(league),
        _espnApi.getTeamSchedule(league, _rawEspnId),
        _espnApi.getNews(league),
        _espnApi.getTeamRoster(league, _rawEspnId),
      ]);

      if (mounted) {
        final loadedGames = results[2] as List<Game>;
        // Extract league logo URL from first game
        String? logoUrl;
        if (loadedGames.isNotEmpty) {
          logoUrl = loadedGames.first.leagueLogoURL;
        }

        setState(() {
          _teamData = results[0] as Map<String, dynamic>?;
          _standings = results[1] as List<StandingEntry>;
          _games = loadedGames;
          _articles = results[3] as List<Article>;
          _athletes = results[4] as List<Map<String, dynamic>>;
          _leagueLogoURL = logoUrl;
          _isLoading = false;
        });

        // Load team images from TheSportsDB
        _loadTeamImages();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadTeamImages() async {
    final teamName = _displayName;
    if (teamName.isEmpty) return;

    final images = await _sportsDbService.getTeamImages(teamName);
    if (mounted && images != null) {
      setState(() => _teamImages = images);
    }
  }

  List<Game> get _teamGames {
    return _games.where((g) => g.homeTeam.id == _rawEspnId || g.awayTeam.id == _rawEspnId).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  Game? get _nextMatch {
    final now = DateTime.now();
    return _teamGames.where((g) => g.date.isAfter(now) || g.isLive).firstOrNull;
  }

  List<String> get _recentForm {
    final now = DateTime.now();
    final pastGames = _teamGames.where((g) => g.date.isBefore(now) && g.isFinal).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return pastGames.take(5).map((game) {
      final isHome = game.homeTeam.id == _rawEspnId;
      final myTeam = isHome ? game.homeTeam : game.awayTeam;
      final opponent = isHome ? game.awayTeam : game.homeTeam;

      final myScore = int.tryParse(myTeam.score ?? '0') ?? 0;
      final oppScore = int.tryParse(opponent.score ?? '0') ?? 0;

      if (myScore > oppScore) return 'W';
      if (myScore < oppScore) return 'L';
      return 'D';
    }).toList().reversed.toList();
  }

  int? get _teamStandingIndex {
    final idx = _standings.indexWhere((s) => s.teamId == _rawEspnId);
    return idx >= 0 ? idx : null;
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final storage = context.watch<StorageService>();
    final isFollowed = storage.isTeamFollowed(_compositeTeamId);
    final isNotificationEnabled = storage.isTeamNotificationEnabled(_compositeTeamId);
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    final expandedH = _fullBannerHeight + topPadding;
    final collapsedH = _minBarHeight + topPadding;
    final currentH = expandedH - (expandedH - collapsedH) * _collapseProgress;

    return Scaffold(
      body: Stack(
        children: [
          // Background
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

  String? _nonEmpty(String? value) => (value?.isNotEmpty == true) ? value : null;

  Widget _buildBanner({
    required double topPadding,
    required double currentHeight,
    required bool isFollowed,
    required bool isNotificationEnabled,
    required StorageService storage,
  }) {
    final progress = _collapseProgress;
    // Use fanart, then banner, then stadium, then placeholder
    // Check for non-empty strings since API may return empty strings
    final bannerUrl = _nonEmpty(_teamImages?.bestFanart) ??
        _nonEmpty(_teamImages?.banner) ??
        _nonEmpty(_teamImages?.stadium) ??
        'https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80';

    return Container(
      height: currentHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _theme.gradientTop,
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
          // Bottom gradient only for text readability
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
          // Team info (fades on scroll)
          Opacity(
            opacity: 1 - progress,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    TeamLogo(url: _logoURL, size: 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayName,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (_venueCountry != null) ...[
                                CountryFlagWidget(country: _venueCountry!, size: 14),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                _venueCountry ?? _venueCity ?? 'Europe',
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
                        TeamLogo(url: _logoURL, size: 24),
                        const SizedBox(width: 8),
                        Text(
                          _displayName,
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
                                  storage.removeTeam(_compositeTeamId);
                                } else {
                                  storage.addTeam({
                                    'id': _compositeTeamId,
                                    'name': _teamInfo?['name'] as String? ?? '',
                                    'displayName': _displayName,
                                    'logoURL': _logoURL ?? '',
                                    'sport': widget.sport,
                                    'league': widget.league,
                                  });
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
                                if (!isFollowed) {
                                  // Auto-follow first (addTeam auto-enables notifications)
                                  storage.addTeam({
                                    'id': _compositeTeamId,
                                    'name': _teamInfo?['name'] as String? ?? '',
                                    'displayName': _displayName,
                                    'logoURL': _logoURL ?? '',
                                    'sport': widget.sport,
                                    'league': widget.league,
                                  });
                                } else if (isNotificationEnabled) {
                                  storage.disableTeamNotification(_compositeTeamId);
                                } else {
                                  storage.enableTeamNotification(_compositeTeamId);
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
          children: TeamTab.values.map((tab) {
            final isSelected = _selectedTab == tab;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  if (_selectedTab != tab) {
                    // Reset scroll position when changing tabs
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
                    Localizer.instance.t('team.tab_${tab.name}'),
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
      case TeamTab.summary:
        return _buildSummaryTab();
      case TeamTab.table:
        return _buildTableTab();
      case TeamTab.matches:
        return _buildMatchesTab();
      case TeamTab.media:
        return _buildMediaTab();
      case TeamTab.squad:
        return _buildSquadTab();
    }
  }

  Widget _buildSummaryTab() {
    final nextMatch = _nextMatch;
    final form = _recentForm;

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8), // Padding from tab bar
        // Next match card
        if (nextMatch != null) ...[
          GlassBackground(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // League header
                Row(
                  children: [
                    if (nextMatch.leagueLogoURL != null) ...[
                      CachedImage(
                        url: nextMatch.leagueLogoURL,
                        width: 20,
                        height: 20,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      nextMatch.leagueName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Match teams
                Row(
                  children: [
                    // Home team
                    Expanded(
                      child: Column(
                        children: [
                          TeamLogo(url: nextMatch.homeTeam.logoURL, size: 60),
                          const SizedBox(height: 8),
                          Text(
                            nextMatch.homeTeam.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                    // Date/Time
                    Column(
                      children: [
                        Text(
                          DateFormat('d MMM', Localizer.instance.lang).format(nextMatch.date),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('HH:mm').format(nextMatch.date),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    // Away team
                    Expanded(
                      child: Column(
                        children: [
                          TeamLogo(url: nextMatch.awayTeam.logoURL, size: 60),
                          const SizedBox(height: 8),
                          Text(
                            nextMatch.awayTeam.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Form indicators
                if (form.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ...form.map((result) => _buildFormCircle(result)),
                      // Placeholder circles for remaining
                      ...List.generate(
                        (6 - form.length).clamp(0, 6),
                        (_) => _buildFormCircle('-'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                // Show all matches
                GestureDetector(
                  onTap: () => setState(() => _selectedTab = TeamTab.matches),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: AppColors.textSecondary.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          Localizer.instance.t('team.show_all_matches'),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        // Standings snippet
        if (_standings.isNotEmpty && _teamStandingIndex != null) ...[
          GlassBackground(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // League header
                Row(
                  children: [
                    if (_leagueLogoURL != null) ...[
                      CachedImage(
                        url: _leagueLogoURL,
                        width: 20,
                        height: 20,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      _sportLeague?.displayName ?? 'League',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Column headers
                _buildStandingsHeader(),
                const SizedBox(height: 8),
                // Standings rows
                ..._buildStandingsSnippet(),
              ],
            ),
          ),
        ],
        // News section
        if (_articles.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              Localizer.instance.t('team.news'),
              style: const TextStyle(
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
        // Squad preview
        if (_athletes.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildSquadPreview(),
        ],
      ]),
    );
  }

  Widget _buildNewsCard(Article article) {
    return GestureDetector(
      onTap: () => _openArticle(article),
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

  Widget _buildSquadPreview() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              Localizer.instance.t('team.squad'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          // First 4 players
          ...(_athletes.take(4).map((athlete) {
            final name = athlete['displayName'] ?? athlete['name'] ?? '';
            final jersey = athlete['jersey']?.toString() ?? '';
            final positionVal = athlete['position'];
            String position = '';
            if (positionVal is String) {
              position = positionVal;
            } else if (positionVal is Map) {
              position = positionVal['displayName']?.toString() ?? '';
            }
            final headshot = (athlete['headshot'] as Map?)?['href'];
            final age = athlete['age'] as int?;

            return Column(
              children: [
                GestureDetector(
                  onTap: () => _navigateToPlayer(
                    name: name,
                    photoURL: headshot,
                    position: position,
                    jersey: jersey,
                    age: age,
                  ),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Row(
                      children: [
                        PlayerPhoto(url: headshot, playerName: name, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                position,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.textSecondary,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  color: AppColors.textSecondary.withValues(alpha: 0.2),
                  indent: 16,
                ),
              ],
            );
          })),
          // Show full squad link
          GestureDetector(
            onTap: () => setState(() => _selectedTab = TeamTab.squad),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    Localizer.instance.t('team.show_full_squad'),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textSecondary,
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

  Widget _buildFormCircle(String result) {
    Color color;
    switch (result) {
      case 'W':
        color = Colors.green;
        break;
      case 'L':
        color = Colors.red;
        break;
      case 'D':
        color = Colors.orange;
        break;
      default:
        color = AppColors.textSecondary.withValues(alpha: 0.5);
    }

    return Container(
      width: 32,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          result,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildStandingsHeader() {
    final l = Localizer.instance;
    return Row(
      children: [
        const SizedBox(width: 24, child: Text('#', style: TextStyle(color: AppColors.textSecondary, fontSize: 12))),
        const SizedBox(width: 8),
        Expanded(child: Text(l.t('team.col_team'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
        SizedBox(width: 32, child: Text(l.t('team.col_played'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
        SizedBox(width: 36, child: Text(l.t('team.col_gd'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
        SizedBox(width: 36, child: Text(l.t('team.col_pts'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
      ],
    );
  }

  List<Widget> _buildStandingsSnippet() {
    final idx = _teamStandingIndex!;
    final startIdx = (idx - 2).clamp(0, _standings.length - 1);
    final endIdx = (idx + 3).clamp(0, _standings.length);

    return List.generate(endIdx - startIdx, (i) {
      final entry = _standings[startIdx + i];
      final isTeam = entry.teamId == _rawEspnId;

      return Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: isTeam ? AppColors.primary.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: _buildStandingsRow(entry, startIdx + i + 1, isTeam),
      );
    });
  }

  Widget _buildStandingsRow(StandingEntry entry, int position, bool isTeam) {
    return Row(
      children: [
        SizedBox(
          width: 24,
          child: Text(
            '$position',
            style: TextStyle(
              color: isTeam ? AppColors.primary : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TeamLogo(url: entry.teamLogoURL, size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            entry.teamName,
            style: TextStyle(
              color: isTeam ? AppColors.primary : AppColors.textPrimary,
              fontSize: 13,
              fontWeight: isTeam ? FontWeight.w600 : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '${entry.gamesPlayed}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            entry.goalDifference >= 0 ? '+${entry.goalDifference}' : '${entry.goalDifference}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: entry.goalDifference > 0
                  ? Colors.green
                  : entry.goalDifference < 0
                      ? Colors.red
                      : AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            '${entry.points}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isTeam ? AppColors.primary : AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTableTab() {
    if (_standings.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text(Localizer.instance.t('team.no_standings'), style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8), // Padding from tab bar
        // League header
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              if (_leagueLogoURL != null) ...[
                CachedImage(
                  url: _leagueLogoURL,
                  width: 24,
                  height: 24,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                _sportLeague?.displayName ?? 'League',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        // Column headers
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: _buildStandingsHeader(),
        ),
        const SizedBox(height: 8),
        // All standings
        ...List.generate(_standings.length, (index) {
          final entry = _standings[index];
          final isTeam = entry.teamId == _rawEspnId;

          return Container(
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: isTeam ? AppColors.primary.withValues(alpha: 0.2) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _buildStandingsRow(entry, index + 1, isTeam),
          );
        }),
      ]),
    );
  }

  Widget _buildMatchesTab() {
    if (_teamGames.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text(Localizer.instance.t('team.no_matches'), style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    // Group games by date
    final groupedGames = <String, List<Game>>{};
    for (final game in _teamGames) {
      final dateKey = DateFormat('EEE, d MMM y', Localizer.instance.lang).format(game.date);
      groupedGames.putIfAbsent(dateKey, () => []).add(game);
    }

    final widgets = <Widget>[];
    widgets.add(const SizedBox(height: 8)); // Padding from tab bar
    groupedGames.forEach((dateKey, games) {
      // Each date group as a card
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassBackground(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Date header with league name
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _theme.surfaceLight.withValues(alpha: 0.5),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dateKey,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        games.first.leagueName,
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              // Status
                              SizedBox(
                                width: 50,
                                child: _buildMatchStatus(game),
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
                                          color: game.homeTeam.isWinner ? AppColors.textPrimary : AppColors.textSecondary,
                                          fontSize: 13,
                                          fontWeight: game.homeTeam.isWinner ? FontWeight.bold : FontWeight.normal,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        game.awayTeam.score ?? '-',
                                        style: TextStyle(
                                          color: game.awayTeam.isWinner ? AppColors.textPrimary : AppColors.textSecondary,
                                          fontSize: 13,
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
                                    _buildMatchTeamRowCompact(game.homeTeam, game),
                                    const SizedBox(height: 4),
                                    _buildMatchTeamRowCompact(game.awayTeam, game),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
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

  Widget _buildMatchStatus(Game game) {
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
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    } else if (game.isFinal) {
      return Text(
        Localizer.instance.t('common.ft'),
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
        ),
      );
    } else {
      return Text(
        DateFormat('HH:mm', Localizer.instance.lang).format(game.date),
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      );
    }
  }

  Widget _buildMatchTeamRowCompact(GameTeam team, Game game) {
    return Row(
      children: [
        TeamLogo(url: team.logoURL, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            team.name,
            style: TextStyle(
              color: game.isFinal && !team.isWinner
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              fontSize: 13,
              fontWeight: team.isWinner ? FontWeight.w600 : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildMediaTab() {
    if (_articles.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text(Localizer.instance.t('team.no_articles'), style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == 0) {
            return const SizedBox(height: 8); // Padding from tab bar
          }
          final article = _articles[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: GestureDetector(
              onTap: () => _openArticle(article),
              child: GlassBackground(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Large image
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
                    // Article info
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            article.headline,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            article.leagueName,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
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
        childCount: _articles.length + 1, // +1 for spacer
      ),
    );
  }

  Widget _buildSquadTab() {
    if (_athletes.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text(Localizer.instance.t('team.no_squad'), style: const TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    }

    final l = Localizer.instance;
    // Sort/filter chips: key → localized label
    final sortChips = <String, String>{
      'position': l.t('team.sort_position'),
      'age': l.t('team.sort_age'),
    };

    final widgets = <Widget>[];
    widgets.add(const SizedBox(height: 8)); // Padding from tab bar

    // Filter chips
    widgets.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: sortChips.entries.map((entry) {
            final key = entry.key;
            final label = entry.value;
            final isSelected = _squadSortBy == key;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _squadSortBy = key),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary.withValues(alpha: 0.3) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected ? AppColors.primary : AppColors.textSecondary.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isSelected ? AppColors.primary : AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );

    if (_squadSortBy == 'age') {
      // Sort by age (youngest to oldest, unknown age at end)
      final sortedAthletes = List<Map<String, dynamic>>.from(_athletes);
      sortedAthletes.sort((a, b) {
        final ageA = a['age'] as int?;
        final ageB = b['age'] as int?;
        if (ageA == null && ageB == null) return 0;
        if (ageA == null) return 1;
        if (ageB == null) return -1;
        return ageA.compareTo(ageB);
      });

      // Build flat list sorted by age
      for (final athlete in sortedAthletes) {
        widgets.add(_buildPlayerRow(athlete));
      }
    } else {
      // Group athletes by position
      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final athlete in _athletes) {
        // Handle position - can be String or Map
        String position = 'Other';
        final positionVal = athlete['position'];
        if (positionVal is String) {
          position = positionVal;
        } else if (positionVal is Map) {
          position = positionVal['displayName']?.toString() ??
                     positionVal['abbreviation']?.toString() ?? 'Other';
        }
        String group;
        if (position.toLowerCase().contains('goalkeeper') || position.toLowerCase().contains('gk')) {
          group = 'goalkeepers';
        } else if (position.toLowerCase().contains('defender') || position.toLowerCase().contains('back')) {
          group = 'defenders';
        } else if (position.toLowerCase().contains('midfielder') || position.toLowerCase().contains('mid')) {
          group = 'midfielders';
        } else if (position.toLowerCase().contains('forward') || position.toLowerCase().contains('striker') || position.toLowerCase().contains('wing')) {
          group = 'forwards';
        } else {
          group = 'others';
        }
        grouped.putIfAbsent(group, () => []).add(athlete);
      }

      // Sort order
      const positionOrder = ['goalkeepers', 'defenders', 'midfielders', 'forwards', 'others'];

      // Grouped players
      for (final group in positionOrder) {
        final players = grouped[group];
        if (players == null || players.isEmpty) continue;

        // Group header
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Text(
              Localizer.instance.t('team.$group'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
              ),
            ),
          ),
        );

        // Players
        for (final athlete in players) {
          widgets.add(_buildPlayerRow(athlete));
        }
      }
    }

    return SliverList(
      delegate: SliverChildListDelegate(widgets),
    );
  }

  Widget _buildPlayerRow(Map<String, dynamic> athlete) {
    final name = athlete['displayName'] ?? athlete['name'] ?? '';
    final jersey = athlete['jersey']?.toString() ?? '';
    final headshot = (athlete['headshot'] as Map?)?['href'];
    final age = athlete['age'] as int?;
    // Handle position - can be String or Map
    final positionVal = athlete['position'];
    String position = '';
    if (positionVal is String) {
      position = positionVal;
    } else if (positionVal is Map) {
      position = positionVal['displayName']?.toString() ?? '';
    }
    // Handle citizenship - can be String or Map
    String citizenship = '';
    final citizenshipVal = athlete['citizenship'];
    final birthCountryVal = athlete['birthCountry'];
    if (citizenshipVal is String) {
      citizenship = citizenshipVal;
    } else if (citizenshipVal is Map) {
      citizenship = citizenshipVal['country']?.toString() ?? '';
    } else if (birthCountryVal is String) {
      citizenship = birthCountryVal;
    } else if (birthCountryVal is Map) {
      citizenship = birthCountryVal['country']?.toString() ?? '';
    }
    // Show age or position based on sort mode
    final showAge = _squadSortBy == 'age';
    final subtitleText = showAge
        ? (age != null ? '$age ${Localizer.instance.t('player.years')}' : position)
        : (citizenship.isEmpty ? position : citizenship);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => _navigateToPlayer(
          name: name,
          photoURL: headshot,
          position: position,
          jersey: jersey,
          age: age,
        ),
        child: GlassBackground(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              // Jersey number or age
                SizedBox(
                width: 32,
                child: Text(
                  _squadSortBy == 'age' ? (age?.toString() ?? '-') : jersey,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ),
              // Player photo
              PlayerPhoto(url: headshot, playerName: name, size: 44),
              const SizedBox(width: 12),
              // Name and info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitleText.isNotEmpty || (!showAge && citizenship.isNotEmpty))
                      Row(
                        children: [
                          if (!showAge && citizenship.isNotEmpty) ...[
                            CountryFlagWidget(country: citizenship, size: 12),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            subtitleText,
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
              const Icon(
                Icons.chevron_right,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToPlayer({
    required String name,
    String? photoURL,
    String position = '',
    String jersey = '',
    int? age,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerDetailView(
          playerName: name,
          playerPhotoURL: photoURL,
          teamName: _displayName,
          teamLogoURL: _logoURL,
          position: position,
          jerseyNumber: jersey,
          age: age,
        ),
      ),
    );
  }

  void _openArticle(Article article) {
    showNewsDetailSheet(context, article);
  }

  Widget _buildBottomNavBar() {
    return Row(
      children: [
        // Main nav bar (Home, Calendar, News, Settings)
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
                    Expanded(child: _buildNavItem(Icons.home_filled, Localizer.instance.t('tab.home'), 0)),
                    Expanded(child: _buildNavItem(Icons.calendar_today_rounded, Localizer.instance.t('tab.calendar'), 1)),
                    Expanded(child: _buildNavItem(Icons.newspaper_rounded, Localizer.instance.t('tab.news'), 2)),
                    Expanded(child: _buildNavItem(Icons.settings_rounded, Localizer.instance.t('tab.settings'), 3)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Search button (separate, floating circle)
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
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: Colors.white,
              size: 24,
            ),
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
    // Navigate to main tab view with selected index
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MainTabView(initialIndex: index),
      ),
    );
  }
}
