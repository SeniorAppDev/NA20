import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../../core/theme/app_colors.dart';
import '../../services/localizer.dart';
import '../../core/theme/theme_provider.dart';
import '../../services/storage_service.dart';
import '../../services/the_sports_db_service.dart';
import '../../services/fotmob_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/news_detail_sheet.dart';
import '../../widgets/country_flag.dart';
import '../../models/article.dart';
import '../main_tab_view.dart';

enum PlayerTab { profile, statistics, career, media }

class PlayerDetailView extends StatefulWidget {
  final String playerName;
  final String? playerPhotoURL;
  final String teamName;
  final String? teamLogoURL;
  final String position;
  final String jerseyNumber;
  final int? age;
  final String playerId;

  const PlayerDetailView({
    super.key,
    required this.playerName,
    this.playerPhotoURL,
    required this.teamName,
    this.teamLogoURL,
    this.position = '',
    this.jerseyNumber = '',
    this.age,
    this.playerId = '',
  });

  @override
  State<PlayerDetailView> createState() => _PlayerDetailViewState();
}

class _PlayerDetailViewState extends State<PlayerDetailView> {
  final _scrollController = ScrollController();
  final _sportsDbService = TheSportsDBService.instance;

  PlayerTab _selectedTab = PlayerTab.profile;
  bool _isLoading = true;
  double _scrollOffset = 0;

  // TheSportsDB data
  Map<String, dynamic>? _playerProfile;
  List<Map<String, dynamic>> _honours = [];
  List<Map<String, dynamic>> _formerTeams = [];
  PlayerImages? _playerImages;
  Map<String, String> _teamBadges = {}; // Cache for team badges
  String? _currentTeamBadge; // Badge for current team

  // FotMob data for statistics
  FotMobPlayerData? _fotMobData;
  FotMobSeasonStats? _selectedSeason;
  bool _isLoadingStats = false;

  // News articles
  List<Article> _articles = [];

  static const double _fullBannerHeight = 260;
  static const double _minBarHeight = 70;

  String get _playerId {
    if (widget.playerId.isNotEmpty) return widget.playerId;
    return widget.playerName.toLowerCase().replaceAll(' ', '-');
  }

  double get _collapseProgress {
    final travel = _fullBannerHeight - _minBarHeight;
    if (travel <= 0) return 0;
    return (_scrollOffset / travel).clamp(0.0, 1.0);
  }

  // Player profile getters
  String get _effectivePosition => _playerProfile?['strPosition'] ?? widget.position;
  int? get _effectiveAge {
    if (_playerProfile != null) {
      final birthDate = _playerProfile!['dateBorn'] as String?;
      if (birthDate != null && birthDate.isNotEmpty) {
        try {
          final birth = DateTime.parse(birthDate);
          final now = DateTime.now();
          int age = now.year - birth.year;
          if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) {
            age--;
          }
          return age;
        } catch (_) {}
      }
    }
    return widget.age;
  }
  String? get _nationality => _playerProfile?['strNationality'];
  String? get _birthLocation => _playerProfile?['strBirthLocation'];
  String? get _height => _playerProfile?['strHeight'];
  String? get _weight => _playerProfile?['strWeight'];
  String? get _preferredFoot => _playerProfile?['strSide'];
  String? get _birthDate => _playerProfile?['dateBorn'];
  String get _effectiveTeamName => _playerProfile?['strTeam'] ?? widget.teamName;

  String? get _bannerImageURL {
    // Prefer fanart (full action photos with backgrounds) for banner
    final fanart1 = _playerProfile?['strFanart1'] as String?;
    if (fanart1 != null && fanart1.isNotEmpty) return fanart1;
    final fanart2 = _playerProfile?['strFanart2'] as String?;
    if (fanart2 != null && fanart2.isNotEmpty) return fanart2;
    // Then try banner
    final banner = _playerProfile?['strBanner'] as String?;
    if (banner != null && banner.isNotEmpty) return banner;
    // Then render (may have transparent bg but better than nothing)
    final render = _playerProfile?['strRender'] as String?;
    if (render != null && render.isNotEmpty) return render;
    // Fallback to PlayerImages
    final imgRender = _playerImages?.render;
    if (imgRender != null && imgRender.isNotEmpty) return imgRender;
    return _playerImages?.thumb;
  }

  String? get _playerCirclePhotoURL {
    final cutout = _playerImages?.cutout;
    if (cutout != null && cutout.isNotEmpty) return cutout;
    final thumb = _playerImages?.thumb;
    if (thumb != null && thumb.isNotEmpty) return thumb;
    return widget.playerPhotoURL;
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

    // Load all data in parallel
    await Future.wait([
      _loadPlayerProfile(),
      _loadPlayerNews(),
    ]);

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadPlayerProfile() async {
    // Search for player to get ID
    final searchResults = await _sportsDbService.searchPlayers(widget.playerName);
    if (searchResults.isEmpty) {
      // Still try to get images even if search fails
      _playerImages = await _sportsDbService.getPlayerImages(widget.playerName);
      return;
    }

    final playerId = searchResults.first.id;

    // Load profile, honours, and career in parallel
    final results = await Future.wait([
      _sportsDbService.getPlayerDetails(playerId),
      _sportsDbService.getPlayerHonours(playerId),
      _sportsDbService.getPlayerCareer(playerId),
      _sportsDbService.getPlayerImages(widget.playerName),
    ]);

    if (mounted) {
      setState(() {
        _playerProfile = results[0] as Map<String, dynamic>?;
        _honours = results[1] as List<Map<String, dynamic>>;
        _formerTeams = results[2] as List<Map<String, dynamic>>;
        _playerImages = results[3] as PlayerImages?;
      });

      // Load team badges for career entries
      _loadTeamBadges();
    }
  }

  Future<void> _loadTeamBadges() async {
    final badges = <String, String>{};

    // Load current team badge first
    final currentTeam = _effectiveTeamName;
    if (currentTeam.isNotEmpty) {
      final currentTeamImages = await _sportsDbService.getTeamImages(currentTeam);
      if (currentTeamImages?.badge != null && currentTeamImages!.badge!.isNotEmpty) {
        _currentTeamBadge = currentTeamImages.badge;
        badges[currentTeam.toLowerCase()] = currentTeamImages.badge!;
        if (mounted) setState(() {});
      }
    }

    // Load former team badges
    for (final team in _formerTeams) {
      final teamName = team['strFormerTeam'] as String?;
      if (teamName == null || teamName.isEmpty) continue;

      final teamImages = await _sportsDbService.getTeamImages(teamName);
      if (teamImages?.badge != null && teamImages!.badge!.isNotEmpty) {
        badges[teamName.toLowerCase()] = teamImages.badge!;
      }
    }

    if (mounted && badges.isNotEmpty) {
      setState(() => _teamBadges = badges);
    }
  }

  Future<void> _loadPlayerNews() async {
    // Search for news about this player using ESPN API
    try {
      final searchQuery = Uri.encodeComponent(widget.playerName);
      final url = 'https://site.api.espn.com/apis/site/v2/sports/soccer/all/news?search=$searchQuery&limit=10';

      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body) as Map<String, dynamic>?;
      if (data == null) return;

      final articlesJson = data['articles'] as List<dynamic>?;
      if (articlesJson == null) return;

      final articles = articlesJson.map((json) {
        final article = json as Map<String, dynamic>;
        final images = article['images'] as List<dynamic>?;
        String? imageURL;
        if (images != null && images.isNotEmpty) {
          imageURL = (images.first as Map<String, dynamic>)['url'] as String?;
        }

        final published = article['published'] as String?;
        DateTime? publishedDate;
        if (published != null) {
          try {
            publishedDate = DateTime.parse(published);
          } catch (_) {}
        }

        return Article(
          id: article['id']?.toString() ?? '',
          headline: article['headline'] as String? ?? '',
          description: article['description'] as String? ?? '',
          imageURL: imageURL,
          linkURL: (article['links'] as Map<String, dynamic>?)?['web']?['href'] as String?,
          published: publishedDate ?? DateTime.now(),
          leagueName: 'Football',
          sport: 'soccer',
          league: 'all',
        );
      }).toList();

      if (mounted) {
        setState(() => _articles = articles);
      }
    } catch (_) {
      // Silently handle news loading errors
    }
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final storage = context.watch<StorageService>();
    final isFollowed = storage.isPlayerFollowed(_playerId);
    final isNotificationEnabled = storage.isPlayerNotificationEnabled(_playerId);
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
    final bannerUrl = _bannerImageURL ??
        'https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80';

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
          // Player info (fades on scroll)
          Opacity(
            opacity: 1 - progress,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Player photo with team badge
                    Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: PlayerPhoto(
                            url: _playerCirclePhotoURL,
                            playerName: widget.playerName,
                            size: 64,
                          ),
                        ),
                        if (widget.teamLogoURL != null)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: TeamLogo(url: widget.teamLogoURL, size: 20),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.playerName,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (_nationality != null) ...[
                                CountryFlagWidget(country: _nationality!, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  _nationality!,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ] else if (widget.position.isNotEmpty)
                                Text(
                                  '$_effectiveTeamName · ${widget.position}',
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
                    child: Text(
                      widget.playerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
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
                              onTap: () => _toggleFollow(storage, isFollowed),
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
                              onTap: () => _toggleNotification(storage, isFollowed, isNotificationEnabled),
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

  void _toggleFollow(StorageService storage, bool isFollowed) {
    if (isFollowed) {
      storage.removePlayer(_playerId);
    } else {
      storage.addPlayer({
        'id': _playerId,
        'name': widget.playerName,
        'club': widget.teamName,
        'imageURL': widget.playerPhotoURL ?? '',
      });
    }
  }

  void _toggleNotification(StorageService storage, bool isFollowed, bool isNotificationEnabled) {
    if (!isFollowed) {
      // Follow first if not followed
      _toggleFollow(storage, false);
      return;
    }
    if (isNotificationEnabled) {
      storage.disablePlayerNotification(_playerId);
    } else {
      storage.enablePlayerNotification(_playerId);
    }
  }

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: GlassBackground(
        borderRadius: 25,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: PlayerTab.values.map((tab) {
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
                    Localizer.instance.t('player.${tab.name}'),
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
      case PlayerTab.profile:
        return _buildProfileTab();
      case PlayerTab.statistics:
        return _buildStatisticsTab();
      case PlayerTab.career:
        return _buildCareerTab();
      case PlayerTab.media:
        return _buildMediaTab();
    }
  }

  Widget _buildProfileTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // About section
        _buildAboutSection(),
        const SizedBox(height: 16),
        // Current Teams section
        _buildCurrentTeamsSection(),
        // News preview
        if (_articles.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildNewsPreviewSection(),
        ],
      ]),
    );
  }

  Widget _buildAboutSection() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Text(
              Localizer.instance.t('player.about'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          // Position
          if (_effectivePosition.isNotEmpty)
            _buildAboutRow(Localizer.instance.t('player.position'), _effectivePosition),
          // Age
          if (_effectiveAge != null)
            _buildAboutRow(
              Localizer.instance.t('player.age'),
              '${_effectiveAge!} ${Localizer.instance.t('player.years')}',
              subtitle: _birthDate != null ? _formatBirthDate(_birthDate!) : null,
            ),
          // Birthplace
          if (_birthLocation != null && _birthLocation!.isNotEmpty)
            _buildAboutRow(Localizer.instance.t('player.birthplace'), _birthLocation!),
          // Nationality
          if (_nationality != null)
            _buildAboutRow(Localizer.instance.t('player.nationality'), _nationality!, showFlag: true),
          // Height
          if (_height != null && _height!.isNotEmpty)
            _buildAboutRow(Localizer.instance.t('player.height'), _height!),
          // Weight
          if (_weight != null && _weight!.isNotEmpty)
            _buildAboutRow(Localizer.instance.t('player.weight'), _weight!),
          // Preferred Foot
          if (_preferredFoot != null && _preferredFoot!.isNotEmpty)
            _buildAboutRow(Localizer.instance.t('player.preferred_foot'), _preferredFoot!),
          // Jersey Number
          if (widget.jerseyNumber.isNotEmpty && widget.jerseyNumber != '0')
            _buildAboutRow(Localizer.instance.t('player.jersey_number'), '#${widget.jerseyNumber}'),
        ],
      ),
    );
  }

  Widget _buildAboutRow(String label, String value, {String? subtitle, bool showFlag = false}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
              const Spacer(),
              if (showFlag && _nationality != null) ...[
                CountryFlagWidget(country: _nationality!, size: 14),
                const SizedBox(width: 6),
              ],
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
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
        Divider(
          height: 1,
          color: AppColors.textSecondary.withValues(alpha: 0.2),
          indent: 16,
        ),
      ],
    );
  }

  String _formatBirthDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('MMMM d, yyyy', Localizer.instance.lang).format(date);
    } catch (_) {
      return dateStr;
    }
  }

  Widget _buildCurrentTeamsSection() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              Localizer.instance.t('player.current_teams'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          // Club team
          _buildTeamRow(
            name: _effectiveTeamName,
            logoURL: _currentTeamBadge ?? widget.teamLogoURL,
            isNationalTeam: false,
          ),
          // National team
          if (_nationality != null) ...[
            Divider(
              height: 1,
              color: AppColors.textSecondary.withValues(alpha: 0.2),
              indent: 60,
            ),
            _buildTeamRow(
              name: '$_nationality ${Localizer.instance.t('player.national_team')}',
              logoURL: null,
              isNationalTeam: true,
              nationality: _nationality,
            ),
          ],
          // Career link
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          GestureDetector(
            onTap: () => setState(() => _selectedTab = PlayerTab.career),
            behavior: HitTestBehavior.opaque,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Text(
                    Localizer.instance.t('player.career'),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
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

  Widget _buildTeamRow({
    required String name,
    String? logoURL,
    required bool isNationalTeam,
    String? nationality,
  }) {
    final hasLogo = logoURL != null && logoURL.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          if (hasLogo)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CachedImage(url: logoURL, width: 40, height: 40),
            )
          else if (isNationalTeam && nationality != null)
            CountryFlagWidget(country: nationality, size: 28)
          else
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _theme.surfaceLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.shield, color: AppColors.textSecondary, size: 20),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsPreviewSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            Localizer.instance.t('player.news'),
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

  Widget _buildStatisticsTab() {
    // Load stats if not already loaded
    if (_fotMobData == null && !_isLoadingStats) {
      _loadFotMobStats();
    }

    if (_isLoadingStats) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 60),
          child: Column(
            children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 12),
              Text(
                Localizer.instance.t('player.loading_stats'),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_fotMobData == null || _fotMobData!.seasonStats.isEmpty) {
      return SliverToBoxAdapter(
        child: GlassBackground(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(
                Icons.bar_chart_rounded,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                Localizer.instance.t('player.no_stats_available'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                Localizer.instance.t('player.no_stats_sub'),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // Filter to club stats only (no national team)
    final clubSeasons = _fotMobData!.seasonStats.where((s) => !s.isNational).toList();

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // Season selector pills
        _buildSeasonSelector(clubSeasons),
        const SizedBox(height: 16),
        // Stats content
        if (_selectedSeason != null)
          _buildStatsContent(_selectedSeason!),
      ]),
    );
  }

  Future<void> _loadFotMobStats() async {
    if (_isLoadingStats) return;
    setState(() => _isLoadingStats = true);

    try {
      // Search for player dynamically by name - works for ANY player
      final data = await FotMobService.instance.getPlayerByName(widget.playerName);
      if (data != null && mounted) {
        setState(() {
          _fotMobData = data;
          // Select first club season
          final clubSeasons = data.seasonStats.where((s) => !s.isNational).toList();
          if (clubSeasons.isNotEmpty) {
            _selectedSeason = clubSeasons.first;
          }
          _isLoadingStats = false;
        });
        return;
      }

      // No player found
      if (mounted) setState(() => _isLoadingStats = false);
    } catch (_) {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  Widget _buildSeasonSelector(List<FotMobSeasonStats> seasons) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: seasons.take(5).map((season) {
          final isSelected = _selectedSeason?.seasonName == season.seasonName &&
              _selectedSeason?.teamName == season.teamName;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedSeason = season);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: isSelected
                      ? null
                      : Border.all(color: AppColors.textSecondary.withValues(alpha: 0.3)),
                ),
                child: Text(
                  season.seasonName,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatsContent(FotMobSeasonStats season) {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Season header with rating
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _theme.surfaceLight.withValues(alpha: 0.5),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        season.seasonName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        season.teamName,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (season.rating != null && season.rating! > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _ratingColor(season.rating!).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, size: 12, color: _ratingColor(season.rating!)),
                        const SizedBox(width: 4),
                        Text(
                          season.rating!.toStringAsFixed(2),
                          style: TextStyle(
                            color: _ratingColor(season.rating!),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          // OVERALL
          _buildStatsSectionHeader(Localizer.instance.t('player.overall')),
          _buildStatRow(Localizer.instance.t('player.appearances'), '${season.appearances}'),
          _buildStatRow(Localizer.instance.t('player.goals'), '${season.goals}', highlight: season.goals > 0),
          _buildStatRow(Localizer.instance.t('player.assists'), '${season.assists}', highlight: season.assists > 0),
          if (season.goals > 0 && season.appearances > 0)
            _buildStatRow(Localizer.instance.t('player.goals_per_match'), (season.goals / season.appearances).toStringAsFixed(2)),
          if (season.assists > 0 && season.appearances > 0)
            _buildStatRow(Localizer.instance.t('player.assists_per_match'), (season.assists / season.appearances).toStringAsFixed(2)),
          // Tournament breakdown
          if (season.tournamentStats.isNotEmpty) ...[
            _buildStatsSectionHeader(Localizer.instance.t('player.by_competition')),
            ...season.tournamentStats.map((t) => _buildTournamentRow(t)),
          ],
        ],
      ),
    );
  }

  Widget _buildTournamentRow(FotMobTournamentStats tournament) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.textSecondary.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tournament.leagueName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${tournament.appearances} ${Localizer.instance.t('player.apps')}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          // Goals
          Container(
            width: 50,
            alignment: Alignment.center,
            child: Column(
              children: [
                Text(
                  '${tournament.goals}',
                  style: TextStyle(
                    color: tournament.goals > 0 ? AppColors.primary : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'G',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          // Assists
          Container(
            width: 50,
            alignment: Alignment.center,
            child: Column(
              children: [
                Text(
                  '${tournament.assists}',
                  style: TextStyle(
                    color: tournament.assists > 0 ? AppColors.primary : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'A',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          // Rating
          if (tournament.rating != null && tournament.rating! > 0)
            Container(
              width: 45,
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _ratingColor(tournament.rating!).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tournament.rating!.toStringAsFixed(1),
                  style: TextStyle(
                    color: _ratingColor(tournament.rating!),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 45),
        ],
      ),
    );
  }

  Color _ratingColor(double rating) {
    if (rating >= 8.0) return AppColors.success;
    if (rating >= 7.0) return AppColors.primary;
    if (rating >= 6.5) return AppColors.warning;
    return AppColors.textSecondary;
  }

  Widget _buildStatsSectionHeader(String title) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: _theme.surfaceLight.withValues(alpha: 0.3),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.textTertiary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value, {bool highlight = false, Color? highlightColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: highlightColor ?? (highlight ? AppColors.primary : Colors.white),
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _formatMinutes(int minutes) {
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      final mins = minutes % 60;
      return '${hours}h ${mins}m';
    }
    return '$minutes\'';
  }

  Widget _buildCareerTab() {
    // Build career list with current team first
    final allTeams = <Map<String, dynamic>>[];

    // Add current team at the top
    if (_effectiveTeamName.isNotEmpty) {
      allTeams.add({
        'strFormerTeam': _effectiveTeamName,
        'strTeamBadge': _currentTeamBadge,
        'strJoined': '',
        'strDeparted': null,
        'isCurrent': true,
      });
    }

    if (_formerTeams.isEmpty && allTeams.isEmpty) {
      return SliverToBoxAdapter(
        child: GlassBackground(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(
                Icons.history_rounded,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                Localizer.instance.t('player.no_career'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Sort former teams by year (most recent first) and add them
    final sortedFormerTeams = List<Map<String, dynamic>>.from(_formerTeams);
    sortedFormerTeams.sort((a, b) {
      final yearA = _extractYear(a['strJoined'] as String?);
      final yearB = _extractYear(b['strJoined'] as String?);
      return yearB.compareTo(yearA);
    });
    allTeams.addAll(sortedFormerTeams);

    final sortedTeams = allTeams;

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 8),
        // Career section
        GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Text(
                      Localizer.instance.t('player.career'),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        SizedBox(
                          width: 40,
                          child: Text(
                            Localizer.instance.t('player.apps'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 40,
                          child: Text(
                            Localizer.instance.t('player.goals'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
              // Team entries
              ...sortedTeams.asMap().entries.map((entry) {
                final index = entry.key;
                final team = entry.value;
                return Column(
                  children: [
                    _buildCareerTeamRow(team),
                    if (index < sortedTeams.length - 1)
                      Divider(
                        height: 1,
                        color: AppColors.textSecondary.withValues(alpha: 0.2),
                        indent: 68,
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
        // Honours section
        if (_honours.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildHonoursSection(),
        ],
      ]),
    );
  }

  Widget _buildCareerTeamRow(Map<String, dynamic> team) {
    final teamName = team['strFormerTeam'] as String? ?? '';
    final joined = team['strJoined'] as String? ?? '';
    final departed = team['strDeparted'] as String?;
    final isCurrent = team['isCurrent'] as bool? ?? false;

    // Try to get badge from API response, then fallback to cached badges
    String? badge = team['strTeamBadge'] as String?;
    if ((badge == null || badge.isEmpty) && teamName.isNotEmpty) {
      badge = _teamBadges[teamName.toLowerCase()];
    }

    String dateRange;
    if (isCurrent) {
      dateRange = Localizer.instance.t('player.current_team');
    } else if (departed != null && departed.isNotEmpty) {
      dateRange = '${_formatCareerDate(joined)} - ${_formatCareerDate(departed)}';
    } else {
      dateRange = '${_formatCareerDate(joined)} - ${Localizer.instance.t('player.present')}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Team badge
          if (badge != null && badge.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CachedImage(url: badge, width: 44, height: 44),
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _theme.surfaceLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.shield, color: AppColors.textSecondary, size: 22),
            ),
          const SizedBox(width: 12),
          // Team info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teamName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  dateRange,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          // Stats (not available from TheSportsDB per-team)
          const SizedBox(
            width: 40,
            child: Text(
              '-',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const SizedBox(
            width: 40,
            child: Text(
              '-',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _extractYear(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 0;
    // Try to extract 4-digit year
    final yearMatch = RegExp(r'(\d{4})').firstMatch(dateStr);
    if (yearMatch != null) {
      return int.tryParse(yearMatch.group(1)!) ?? 0;
    }
    return 0;
  }

  String _formatCareerDate(String dateStr) {
    if (dateStr.isEmpty) return '';
    if (dateStr.length == 4) return dateStr; // Already just a year

    // Try to parse and format
    try {
      final parts = dateStr.split(' ');
      if (parts.length >= 2) {
        final month = parts[0].substring(0, 3);
        final year = parts.last;
        return '$month $year';
      }
    } catch (_) {}
    return dateStr;
  }

  Widget _buildHonoursSection() {
    // Sort honours by year (most recent first)
    final sortedHonours = List<Map<String, dynamic>>.from(_honours);
    sortedHonours.sort((a, b) {
      final seasonA = a['strSeason'] as String? ?? '';
      final seasonB = b['strSeason'] as String? ?? '';
      final yearA = _extractYear(seasonA);
      final yearB = _extractYear(seasonB);
      return yearB.compareTo(yearA);
    });

    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Text(
              Localizer.instance.t('player.honours'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Divider(height: 1, color: AppColors.textSecondary.withValues(alpha: 0.2)),
          ...sortedHonours.take(8).toList().asMap().entries.map((entry) {
            final index = entry.key;
            final honour = entry.value;
            final title = honour['strHonour'] as String? ?? '';
            final team = honour['strTeam'] as String? ?? '';
            final season = honour['strSeason'] as String? ?? '';

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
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
                            Text(
                              '$team · $season',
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
                ),
                if (index < sortedHonours.take(8).length - 1)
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
                Icons.newspaper_rounded,
                color: AppColors.textSecondary.withValues(alpha: 0.4),
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                Localizer.instance.t('player.no_news_available'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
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
