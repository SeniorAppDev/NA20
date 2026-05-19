import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../models/team.dart';
import '../../models/sport_league.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../services/espn_api_service.dart';
import '../../services/search_service.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/follow_button.dart';

class FollowTeamsView extends StatefulWidget {
  final VoidCallback onContinue;
  final VoidCallback? onSkip;
  final VoidCallback? onBack;

  const FollowTeamsView({
    super.key,
    required this.onContinue,
    this.onSkip,
    this.onBack,
  });

  @override
  State<FollowTeamsView> createState() => _FollowTeamsViewState();
}

class _FollowTeamsViewState extends State<FollowTeamsView> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  List<Team> _teams = [];
  List<Team> _searchResults = [];
  final Set<String> _seenTeamIds = {};
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isSearching = false;
  int _loadedLeagueIndex = 0;

  static const int _teamsPerLeague = 3;

  List<SportLeague> get _leaguesToLoad => SupportedLeagues.all;

  bool get _isActivelySearching => _searchController.text.isNotEmpty;

  List<Team> get _displayedTeams =>
      _isActivelySearching ? _searchResults : _teams;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadNextBatch();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isActivelySearching &&
        !_isLoadingMore) {
      _loadNextBatch();
    }
  }

  Future<void> _loadNextBatch() async {
    if (_isLoadingMore || _loadedLeagueIndex >= _leaguesToLoad.length) return;

    setState(() {
      if (_teams.isEmpty) {
        _isLoading = true;
      } else {
        _isLoadingMore = true;
      }
    });

    final api = ESPNAPIService.instance;
    int addedThisCycle = 0;

    while (_loadedLeagueIndex < _leaguesToLoad.length && addedThisCycle < 15) {
      final batchEnd = (_loadedLeagueIndex + 5).clamp(0, _leaguesToLoad.length);
      final batchLeagues = _leaguesToLoad.sublist(_loadedLeagueIndex, batchEnd);

      final results = await Future.wait(
        batchLeagues.map((league) async {
          try {
            final teams = await api.getTeams(league);
            return teams.take(_teamsPerLeague).toList();
          } catch (e) {
            return <Team>[];
          }
        }),
      );

      _loadedLeagueIndex = batchEnd;

      for (final leagueTeams in results) {
        for (final team in leagueTeams) {
          if (!_seenTeamIds.contains(team.id)) {
            _seenTeamIds.add(team.id);
            _teams.add(team);
            addedThisCycle++;
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _searchTeams(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);

    await Future.delayed(const Duration(milliseconds: 300));
    if (_searchController.text != query) return;

    final results = await SearchService.instance.searchTeams(query);
    if (mounted && _searchController.text == query) {
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    }
  }

  String _getSubtitle(Team team) {
    final matched = _leaguesToLoad.firstWhere(
      (l) => l.sport == team.sport && l.league == team.league,
      orElse: () => SupportedLeagues.epl,
    );
    return matched.country.isNotEmpty ? matched.country : matched.displayName;
  }

  String? _getCountryFlagURL(String country) {
    final map = {
      'england': 'eng',
      'spain': 'esp',
      'italy': 'ita',
      'germany': 'ger',
      'france': 'fra',
      'portugal': 'por',
      'netherlands': 'ned',
      'usa': 'usa',
      'brazil': 'bra',
      'argentina': 'arg',
      'saudi arabia': 'ksa',
    };
    final code = map[country.toLowerCase()];
    if (code == null) return null;
    return 'https://a.espncdn.com/i/teamlogos/countries/500/$code.png';
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();

    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.navyDark, AppColors.navyLight],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            // Scrollable content - extends to top, scrolls behind header
            Positioned.fill(
              child: _buildScrollableContent(storage),
            ),

            // Top gradient fade overlay - fades content as it scrolls under
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                child: Container(
                  height: topPadding + 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.navyDark,
                        AppColors.navyDark.withValues(alpha: 0.95),
                        AppColors.navyDark.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.6, 1.0],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),

            // Header row - positioned below safe area
            Positioned(
              left: 0,
              right: 0,
              top: topPadding,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    // Back button - fully rounded circle
                    SizedBox(
                      width: 70,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onTap: widget.onBack,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.navySurface,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.chevron_left,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        Localizer.instance.t('onboarding.follow_teams'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    // Skip button - pill shaped
                    SizedBox(
                      width: 70,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: GestureDetector(
                          onTap: widget.onSkip ?? widget.onContinue,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.navySurface,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              Localizer.instance.t('onboarding.skip'),
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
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

            // Floating bottom bar - no SafeArea constraint
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomBar(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollableContent(StorageService storage) {
    final topPadding = MediaQuery.of(context).padding.top;

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        // Top padding so content starts below header
        SliverToBoxAdapter(
          child: SizedBox(height: topPadding + 56),
        ),

        // Title
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              Localizer.instance.t('onboarding.choose_teams'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        // Content
        if (_isLoading && !_isActivelySearching)
          const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          )
        else if (_isSearching && _searchResults.isEmpty)
          const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          )
        else if (_displayedTeams.isEmpty && _isActivelySearching)
          SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search, size: 32, color: AppColors.textTertiary),
                  const SizedBox(height: 12),
                  Text(
                    Localizer.instance.t('onboarding.no_teams'),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GlassBackground(
                borderRadius: 12,
                child: Column(
                  children: [
                    for (int i = 0; i < _displayedTeams.length; i++) ...[
                      _buildTeamRow(
                        _displayedTeams[i],
                        storage.isTeamFollowed(_displayedTeams[i].id),
                        storage,
                      ),
                      if (i < _displayedTeams.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 60),
                          child: Divider(
                            height: 1,
                            color: AppColors.navySurfaceLight,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),

        // Loading more indicator
        if (_isLoadingMore && !_isActivelySearching)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            ),
          ),

        // Bottom padding for the floating bottom bar
        SliverToBoxAdapter(
          child: SizedBox(height: 180 + MediaQuery.of(context).padding.bottom),
        ),
      ],
    );
  }

  Widget _buildTeamRow(Team team, bool isFollowed, StorageService storage) {
    final matched = _leaguesToLoad.firstWhere(
      (l) => l.sport == team.sport && l.league == team.league,
      orElse: () => SupportedLeagues.epl,
    );
    final flagURL = _getCountryFlagURL(matched.country);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          // Team logo
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TeamLogo(url: team.logoURL, size: 36),
          ),
          const SizedBox(width: 12),

          // Team name + country
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  team.displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (flagURL != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: Image.network(
                          flagURL,
                          width: 16,
                          height: 12,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        matched.country.isNotEmpty ? matched.country : _getSubtitle(team),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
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

          // Follow button
          FollowButton(
            isFollowing: isFollowed,
            style: FollowButtonStyle.compact,
            onPressed: () {
              if (isFollowed) {
                storage.removeTeam(team.id);
              } else {
                storage.addTeam(team.toStorageDict());
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 24,
        bottom: MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.transparent, AppColors.navyDark],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.navySurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Search bar - solid background
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.navySurfaceLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: _searchTeams,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: Localizer.instance.t('onboarding.search_team'),
                        hintStyle: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 15,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        _searchTeams('');
                      },
                      child: const Icon(
                        Icons.cancel,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Next button
            GestureDetector(
              onTap: widget.onContinue,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  Localizer.instance.t('onboarding.next'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
