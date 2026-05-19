import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../models/sport_league.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../services/espn_api_service.dart';
import '../../services/search_service.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/follow_button.dart';

class AthleteData {
  final String id;
  final String name;
  final String teamName;
  final String? headshotURL;

  AthleteData({
    required this.id,
    required this.name,
    required this.teamName,
    this.headshotURL,
  });

  factory AthleteData.fromESPN(Map<String, dynamic> json, String teamName) {
    final rawId = json['id']?.toString() ?? '';

    String name = '';
    if (json['displayName'] != null) {
      name = json['displayName'] as String;
    } else if (json['fullName'] != null) {
      name = json['fullName'] as String;
    } else if (json['name'] != null) {
      name = json['name'] as String;
    }

    String? headshotURL;
    // Try headshot.href first
    final headshot = json['headshot'] as Map<String, dynamic>?;
    if (headshot != null && headshot['href'] != null) {
      headshotURL = headshot['href'] as String?;
    }
    // Try photo field
    if (headshotURL == null && json['photo'] != null) {
      headshotURL = json['photo'] as String?;
    }
    // Try athlete ref link pattern
    if (headshotURL == null) {
      final links = json['links'] as List<dynamic>?;
      if (links != null) {
        for (final link in links) {
          final linkMap = link as Map<String, dynamic>?;
          if (linkMap != null && linkMap['rel']?.toString().contains('headshot') == true) {
            headshotURL = linkMap['href'] as String?;
            break;
          }
        }
      }
    }
    // Construct ESPN headshot URL from player ID as fallback
    if (headshotURL == null && rawId.isNotEmpty) {
      headshotURL = 'https://a.espncdn.com/i/headshots/soccer/players/full/$rawId.png';
    }

    return AthleteData(
      id: rawId,
      name: name,
      teamName: teamName,
      headshotURL: headshotURL,
    );
  }
}

class FollowPlayersView extends StatefulWidget {
  final VoidCallback onComplete;
  final VoidCallback? onSkip;
  final VoidCallback? onBack;

  const FollowPlayersView({
    super.key,
    required this.onComplete,
    this.onSkip,
    this.onBack,
  });

  @override
  State<FollowPlayersView> createState() => _FollowPlayersViewState();
}

class _FollowPlayersViewState extends State<FollowPlayersView> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  final List<AthleteData> _athletes = [];
  List<AthleteData> _searchResults = [];
  final Set<String> _seenPlayerIds = {};
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isSearching = false;
  int _loadedLeagueIndex = 0;

  static const int _teamsPerLeague = 2;
  static const int _playersPerTeam = 4;

  List<SportLeague> get _leaguesToLoad => SupportedLeagues.all;

  bool get _isActivelySearching => _searchController.text.length >= 3;

  List<AthleteData> get _displayedAthletes =>
      _isActivelySearching ? _searchResults : _athletes;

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
      if (_athletes.isEmpty) {
        _isLoading = true;
      } else {
        _isLoadingMore = true;
      }
    });

    final api = ESPNAPIService.instance;
    int addedThisCycle = 0;

    while (_loadedLeagueIndex < _leaguesToLoad.length && addedThisCycle < 15) {
      final league = _leaguesToLoad[_loadedLeagueIndex];
      _loadedLeagueIndex++;

      try {
        final teams = await api.getTeams(league);
        final selectedTeams = teams.take(_teamsPerLeague).toList();

        for (final team in selectedTeams) {
          final compositeId = team.id;
          final parts = compositeId.split('-');
          final espnId = parts.length >= 3 ? parts.sublist(2).join('-') : compositeId;

          try {
            final players = await api.getTeamRoster(league, espnId);
            final limitedPlayers = players.take(_playersPerTeam).toList();

            for (final playerJSON in limitedPlayers) {
              final athlete = AthleteData.fromESPN(playerJSON, team.displayName);
              if (athlete.id.isNotEmpty && !_seenPlayerIds.contains(athlete.id)) {
                _seenPlayerIds.add(athlete.id);
                _athletes.add(athlete);
                addedThisCycle++;
              }
            }
          } catch (e) {
            // Skip this team's roster
          }
        }
      } catch (e) {
        // Skip this league
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _searchPlayers(String query) async {
    if (query.length < 3) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);

    await Future.delayed(const Duration(milliseconds: 400));
    if (_searchController.text != query) return;

    final results = await SearchService.instance.searchPlayers(query);
    if (mounted && _searchController.text == query) {
      setState(() {
        _searchResults = results.map((r) => AthleteData(
          id: r.id,
          name: r.name,
          teamName: r.club,
          headshotURL: r.imageURL,
        )).toList();
        _isSearching = false;
      });
    }
  }

  Future<void> _finishOnboarding() async {
    widget.onComplete();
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
                        Localizer.instance.t('onboarding.follow_players'),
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
                          onTap: widget.onSkip ?? _finishOnboarding,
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

            // Floating bottom bar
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
              Localizer.instance.t('onboarding.choose_players'),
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
        else if (_searchController.text.isNotEmpty && _searchController.text.length < 3)
          SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search, size: 32, color: AppColors.textTertiary),
                  const SizedBox(height: 12),
                  Text(
                    Localizer.instance.t('onboarding.type_3_chars'),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_isSearching && _searchResults.isEmpty)
          const SliverFillRemaining(
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          )
        else if (_displayedAthletes.isEmpty && _isActivelySearching)
          SliverFillRemaining(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person, size: 32, color: AppColors.textTertiary),
                  const SizedBox(height: 12),
                  Text(
                    Localizer.instance.t('onboarding.no_players'),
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
                    for (int i = 0; i < _displayedAthletes.length; i++) ...[
                      _buildPlayerRow(
                        _displayedAthletes[i],
                        storage.isPlayerFollowed(_displayedAthletes[i].id),
                        storage,
                      ),
                      if (i < _displayedAthletes.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 68),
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

  Widget _buildPlayerRow(AthleteData athlete, bool isFollowed, StorageService storage) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // Circular player photo
          PlayerPhoto(
            url: athlete.headshotURL,
            playerName: athlete.name,
            size: 44,
          ),
          const SizedBox(width: 12),

          // Player name + team
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  athlete.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (athlete.teamName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    athlete.teamName,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),

          // Follow button
          FollowButton(
            isFollowing: isFollowed,
            style: FollowButtonStyle.compact,
            onPressed: () {
              if (isFollowed) {
                storage.removePlayer(athlete.id);
              } else {
                final dict = <String, String>{
                  'id': athlete.id,
                  'name': athlete.name,
                };
                if (athlete.teamName.isNotEmpty) {
                  dict['teamName'] = athlete.teamName;
                }
                if (athlete.headshotURL != null) {
                  dict['photoUrl'] = athlete.headshotURL!;
                }
                storage.addPlayer(dict);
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
                      onChanged: _searchPlayers,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: Localizer.instance.t('onboarding.search_player'),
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
                        _searchPlayers('');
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

            // Done button
            GestureDetector(
              onTap: _finishOnboarding,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  Localizer.instance.t('onboarding.done'),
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
