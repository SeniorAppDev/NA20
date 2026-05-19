import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../models/game.dart';
import '../../models/sport_league.dart';
import '../../models/team.dart';
import '../../models/transfer.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../services/espn_api_service.dart';
import '../../services/the_sports_db_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/follow_button.dart';
import '../../widgets/segmented_control.dart';
import '../team_detail/team_detail_view.dart';
import '../player_detail/player_detail_view.dart';
import '../match_detail/match_detail_view.dart';

class HomeView extends StatefulWidget {
  final VoidCallback? onNavigateToSearch;

  const HomeView({super.key, this.onNavigateToSearch});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with SingleTickerProviderStateMixin {
  int _selectedTab = 0; // 0 = Teams, 1 = Players
  final Map<String, List<Game>> _teamGames = {};
  bool _isLoading = false;
  int _lastTeamCount = 0; // Track team count to detect changes
  Timer? _liveRefreshTimer; // 30-second refresh timer for live matches

  // Search state
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<Team> _teamResults = [];
  List<PlayerSearchResult> _playerResults = [];
  bool _isSearchLoading = false;

  // Scroll tracking
  final ScrollController _teamsScrollController = ScrollController();
  final ScrollController _playersScrollController = ScrollController();
  double _scrollOffset = 0;

  @override
  void initState() {
    super.initState();
    _loadTeamGames();
    _teamsScrollController.addListener(_onTeamsScroll);
    _playersScrollController.addListener(_onPlayersScroll);
  }

  void _startLiveRefreshTimerIfNeeded() {
    // Check if there are any live matches
    final hasLiveMatches = _teamGames.values.any(
      (games) => games.any((g) => g.isLive),
    );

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
    // Only refresh teams that have live matches to minimize API calls
    final storage = context.read<StorageService>();

    for (final teamData in storage.followedTeams) {
      final teamId = teamData['id'] ?? '';
      final games = _teamGames[teamId] ?? [];

      // Skip if no live matches for this team
      if (!games.any((g) => g.isLive)) continue;

      final sport = teamData['sport'] ?? 'soccer';
      final league = teamData['league'] ?? 'eng.1';

      final sportLeague = SupportedLeagues.all.firstWhere(
        (l) => l.sport == sport && l.league == league,
        orElse: () => SupportedLeagues.epl,
      );

      final prefix = '$sport-$league-';
      final espnId = teamId.startsWith(prefix)
          ? teamId.substring(prefix.length)
          : teamId;

      try {
        final updatedGames = await ESPNAPIService.instance.getTeamSchedule(sportLeague, espnId);
        if (mounted) {
          setState(() => _teamGames[teamId] = updatedGames);
        }
      } catch (_) {}
    }

    // Check if we should continue the timer
    _startLiveRefreshTimerIfNeeded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final storage = context.read<StorageService>();
    final currentCount = storage.followedTeams.length;
    // Reload if team count changed (new team followed or unfollowed)
    if (currentCount != _lastTeamCount && _lastTeamCount > 0) {
      _loadTeamGames();
    }
    _lastTeamCount = currentCount;
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _teamsScrollController.dispose();
    _playersScrollController.dispose();
    super.dispose();
  }

  void _onTeamsScroll() {
    setState(() => _scrollOffset = _teamsScrollController.offset);
  }

  void _onPlayersScroll() {
    setState(() => _scrollOffset = _playersScrollController.offset);
  }

  void _activateSearch() {
    setState(() => _isSearching = true);
    // Focus after animation starts
    Future.delayed(const Duration(milliseconds: 100), () {
      _searchFocusNode.requestFocus();
    });
  }

  void _dismissSearch() {
    _searchFocusNode.unfocus();
    setState(() {
      _isSearching = false;
      _searchController.clear();
      _teamResults = [];
      _playerResults = [];
    });
    // Reload games when search is dismissed (user may have followed new teams)
    _loadTeamGames();
  }

  Future<void> _performSearch(String query) async {
    if (query.length < 2) {
      setState(() {
        _teamResults = [];
        _playerResults = [];
      });
      return;
    }

    setState(() => _isSearchLoading = true);

    try {
      if (_selectedTab == 0) {
        // Search teams across all leagues
        final results = <Team>[];
        await Future.wait(
          SupportedLeagues.all.map((league) async {
            try {
              final teams = await ESPNAPIService.instance.getTeams(league);
              results.addAll(teams.where((t) =>
                  t.displayName.toLowerCase().contains(query.toLowerCase())));
            } catch (_) {}
          }),
        );
        if (mounted) {
          setState(() {
            _teamResults = results.take(20).toList();
            _isSearchLoading = false;
          });
        }
      } else {
        // Search players
        final results = await TheSportsDBService.instance.searchPlayers(query);
        if (mounted) {
          setState(() {
            _playerResults = results;
            _isSearchLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isSearchLoading = false);
    }
  }

  Future<void> _loadTeamGames() async {
    final storage = context.read<StorageService>();
    if (storage.followedTeams.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);

    final allGames = <String, List<Game>>{};

    await Future.wait(
      storage.followedTeams.map((teamData) async {
        final teamId = teamData['id'] ?? '';
        final sport = teamData['sport'] ?? 'soccer';
        final league = teamData['league'] ?? 'eng.1';

        final sportLeague = SupportedLeagues.all.firstWhere(
          (l) => l.sport == sport && l.league == league,
          orElse: () => SupportedLeagues.epl,
        );

        // Extract ESPN team ID from composite ID
        final prefix = '$sport-$league-';
        final espnId = teamId.startsWith(prefix)
            ? teamId.substring(prefix.length)
            : teamId;

        try {
          final games = await ESPNAPIService.instance.getTeamSchedule(sportLeague, espnId);
          allGames[teamId] = games;
        } catch (e) {
          allGames[teamId] = [];
        }
      }),
    );

    if (mounted) {
      setState(() {
        _teamGames.clear();
        _teamGames.addAll(allGames);
        _isLoading = false;
        _lastTeamCount = storage.followedTeams.length;
      });
      // Start live refresh timer if there are live matches
      _startLiveRefreshTimerIfNeeded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.watch<StorageService>();

    return Stack(
      children: [
        Column(
          children: [
            // Segmented control at top
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SegmentedControl<int>(
                segments: const [0, 1],
                selected: _selectedTab,
                labelBuilder: (segment) => segment == 0 ? Localizer.instance.t('home.my_teams') : Localizer.instance.t('home.my_players'),
                onChanged: (value) {
                  setState(() {
                    _selectedTab = value;
                    _isSearching = false;
                    _searchController.clear();
                    _teamResults = [];
                    _playerResults = [];
                    _scrollOffset = 0;
                  });
                },
              ),
            ),

            // Content
            Expanded(
              child: _selectedTab == 0
                  ? _buildTeamsContent(storage)
                  : _buildPlayersContent(storage),
            ),
          ],
        ),
        // Gradient fade overlay - only visible when scrolling
        Positioned(
          top: 56,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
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
          ),
        ),
      ],
    );
  }

  // ============ TEAMS TAB ============

  Widget _buildTeamsContent(StorageService storage) {
    final teams = storage.followedTeams;

    // Empty state or searching (empty state handles both with animation)
    if (teams.isEmpty || _isSearching) {
      return _buildTeamsEmptyOrSearchState(storage);
    }

    if (_isLoading && _teamGames.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTeamGames,
      color: AppColors.primary,
      child: ListView.builder(
        controller: _teamsScrollController,
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: 140 + MediaQuery.of(context).padding.bottom,
        ),
        itemCount: teams.length + 1,
        itemBuilder: (context, index) {
          if (index == teams.length) {
            return _buildAddTeamButton();
          }
          return _buildFollowedTeamCard(teams[index], storage);
        },
      ),
    );
  }

  Widget _buildTeamsEmptyOrSearchState(StorageService storage) {
    return Column(
      children: [
        // Animated spacer - pushes content to center when not searching, collapses when searching
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          height: _isSearching ? 12 : MediaQuery.of(context).size.height * 0.25,
        ),

        // Title - animates alignment and size
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: _isSearching ? Alignment.centerLeft : Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: _isSearching ? 17 : 20,
              fontWeight: FontWeight.bold,
            ),
            child: Text(Localizer.instance.t('home.follow_teams')),
          ),
        ),

        const SizedBox(height: 16),

        // Search input - same element, just animates size/padding
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _isSearching ? 16 : 32),
          child: GestureDetector(
            onTap: _isSearching ? null : _activateSearch,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: GlassBackground(
                borderRadius: _isSearching ? 10 : 24,
                padding: EdgeInsets.symmetric(
                  horizontal: _isSearching ? 12 : 20,
                  vertical: _isSearching ? 4 : 14,
                ),
                child: _isSearching
                    ? Row(
                        children: [
                          const Icon(Icons.search, color: AppColors.textSecondary, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              style: const TextStyle(color: Colors.white, fontSize: 15),
                              decoration: InputDecoration(
                                hintText: Localizer.instance.t('home.search_team'),
                                hintStyle: const TextStyle(color: AppColors.textSecondary),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              onChanged: _performSearch,
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                setState(() {
                                  _teamResults = [];
                                  _playerResults = [];
                                });
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.close, color: AppColors.textSecondary, size: 16),
                              ),
                            ),
                          GestureDetector(
                            onTap: _dismissSearch,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Text(
                                Localizer.instance.t('home.done'),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.search, size: 16, color: AppColors.textSecondary),
                          const SizedBox(width: 8),
                          Text(
                            Localizer.instance.t('home.add_team'),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),

        // Search results
        if (_isSearching)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _buildTeamSearchResults(storage),
            ),
          ),
      ],
    );
  }

  Widget _buildTeamSearchResults(StorageService storage) {
    if (_isSearchLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_searchController.text.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search, size: 32, color: AppColors.textTertiary),
            const SizedBox(height: 12),
            Text(
              Localizer.instance.t('home.search_teams'),
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_teamResults.isEmpty && _searchController.text.length >= 2) {
      return Center(
        child: Text(
          Localizer.instance.t('home.no_team_found'),
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
      );
    }

    if (_teamResults.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 140 + MediaQuery.of(context).padding.bottom,
      ),
      child: GlassBackground(
        borderRadius: 12,
        child: Column(
          children: [
            for (int i = 0; i < _teamResults.length; i++) ...[
              _buildTeamSearchResult(
                _teamResults[i],
                storage.followedTeams.any((t) => t['id'] == _teamResults[i].id),
                storage,
              ),
              if (i < _teamResults.length - 1)
                Divider(height: 1, color: AppColors.navySurfaceLight, indent: 68),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTeamSearchResult(Team team, bool isFollowed, StorageService storage) {
    final leagueInfo = SupportedLeagues.all.firstWhere(
      (l) => l.sport == team.sport && l.league == team.league,
      orElse: () => SupportedLeagues.epl,
    );

    // Extract ESPN team ID from composite ID
    final prefix = '${team.sport}-${team.league}-';
    final espnId = team.id.startsWith(prefix) ? team.id.substring(prefix.length) : team.id;

    return GestureDetector(
      onTap: () => _navigateToTeamDetail(team.sport, team.league, espnId, team.displayName),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            TeamLogo(url: team.logoURL, size: 40),
            const SizedBox(width: 12),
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
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(leagueInfo.flagEmoji, style: const TextStyle(fontSize: 12)),
                      const SizedBox(width: 4),
                      Text(
                        leagueInfo.country,
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            FollowButton(
              isFollowing: isFollowed,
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
      ),
    );
  }

  Widget _buildAddTeamButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        onTap: _activateSearch,
        child: GlassBackground(
          borderRadius: 12,
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 13, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                Localizer.instance.t('home.add_team'),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFollowedTeamCard(Map<String, String> teamData, StorageService storage) {
    final teamId = teamData['id'] ?? '';
    final teamName = teamData['displayName'] ?? teamData['name'] ?? '';
    final logoURL = teamData['logoURL'];
    final sport = teamData['sport'] ?? '';
    final league = teamData['league'] ?? '';

    // Extract ESPN team ID for navigation
    final prefix = '$sport-$league-';
    final espnId = teamId.startsWith(prefix) ? teamId.substring(prefix.length) : teamId;

    final games = _teamGames[teamId] ?? [];

    // Get display games: live > last result + upcoming (always show 3 if available)
    final live = games.where((g) => g.isLive).toList();
    List<Game> displayGames;
    if (live.isNotEmpty) {
      // Show live match first, then fill with upcoming
      displayGames = [live.first];
      final upcoming = games.where((g) => g.isScheduled).toList()..sort((a, b) => a.date.compareTo(b.date));
      displayGames.addAll(upcoming.take(3 - displayGames.length));
    } else {
      // No live: show finished (most recent) + upcoming to fill 3 slots
      final finishedGames = games.where((g) => g.isFinal).toList()
        ..sort((a, b) => b.date.compareTo(a.date)); // Most recent first
      final upcoming = games.where((g) => g.isScheduled).toList()
        ..sort((a, b) => a.date.compareTo(b.date)); // Soonest first

      displayGames = [];

      // Strategy: 1 FT + 2 upcoming if possible, otherwise fill with what's available
      if (upcoming.isNotEmpty && finishedGames.isNotEmpty) {
        // Have both: 1 FT + up to 2 upcoming
        displayGames.add(finishedGames.first);
        displayGames.addAll(upcoming.take(2));
      } else if (upcoming.isNotEmpty) {
        // Only upcoming: show up to 3 upcoming
        displayGames.addAll(upcoming.take(3));
      } else if (finishedGames.isNotEmpty) {
        // Only finished: show up to 3 most recent FT
        displayGames.addAll(finishedGames.take(3));
      }
    }

    // Next date label
    String? nextDateLabel;
    final hasLive = live.isNotEmpty;
    if (!hasLive) {
      final nextUpcoming = games.where((g) => g.isScheduled).toList()..sort((a, b) => a.date.compareTo(b.date));
      if (nextUpcoming.isNotEmpty) {
        nextDateLabel = _getRelativeDateLabel(nextUpcoming.first.date);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassBackground(
        borderRadius: 12,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 8, top: 8, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _navigateToTeamDetail(sport, league, espnId, teamName),
                      child: Row(
                        children: [
                          TeamLogo(url: logoURL, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              teamName,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 10, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                  if (nextDateLabel != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      nextDateLabel,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: Colors.white, size: 18),
                    color: AppColors.navySurface,
                    onSelected: (value) {
                      if (value == 'unfollow') {
                        storage.removeTeam(teamId);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'unfollow',
                        child: Row(
                          children: [
                            const Icon(Icons.heart_broken, color: AppColors.error, size: 16),
                            const SizedBox(width: 8),
                            Text(Localizer.instance.t('common.unfollow'), style: const TextStyle(color: AppColors.error)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Matches
            if (displayGames.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                child: Column(
                  children: [
                    Divider(height: 1, color: AppColors.navyDivider),
                    const SizedBox(height: 16),
                    Text(
                      Localizer.instance.t('home.no_upcoming'),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              )
            else
              ...displayGames.map((game) => Column(
                children: [
                  Divider(height: 1, color: AppColors.navyDivider),
                  _buildCompactMatchRow(game),
                ],
              )),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactMatchRow(Game game) {
    return GestureDetector(
      onTap: () => _navigateToMatchDetail(game),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Column(
                children: [
                  if (game.isLive)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.liveRed,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        Localizer.instance.t('common.live'),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    )
                  else if (game.isFinal)
                    Text(Localizer.instance.t('common.ft'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600))
                  else ...[
                    Text(
                      _getShortDateLabel(game.date),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      _getTimeString(game.date),
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                  ],
                ],
              ),
            ),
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTeamRow(game.homeTeam, game.isScheduled),
                  const SizedBox(height: 6),
                  _buildTeamRow(game.awayTeam, game.isScheduled),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTeamRow(GameTeam team, bool isScheduled) {
    return Row(
      children: [
        TeamLogo(url: team.logoURL, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            team.name,
            style: TextStyle(
              color: team.isWinner || isScheduled ? Colors.white : AppColors.textSecondary,
              fontSize: 12,
              fontWeight: team.isWinner ? FontWeight.w600 : FontWeight.normal,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // ============ PLAYERS TAB ============

  Widget _buildPlayersContent(StorageService storage) {
    final players = storage.followedPlayers;

    if (players.isEmpty || _isSearching) {
      return _buildPlayersEmptyOrSearchState(storage);
    }

    return ListView(
      controller: _playersScrollController,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 140 + MediaQuery.of(context).padding.bottom,
      ),
      children: [
        GlassBackground(
          borderRadius: 12,
          child: Column(
            children: [
              for (int i = 0; i < players.length; i++) ...[
                _buildPlayerRow(players[i]),
                if (i < players.length - 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 68),
                    child: Divider(height: 1, color: AppColors.navySurfaceLight),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        _buildAddPlayerButton(),
      ],
    );
  }

  Widget _buildPlayersEmptyOrSearchState(StorageService storage) {
    return Column(
      children: [
        // Animated spacer - pushes content to center when not searching
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          height: _isSearching ? 12 : MediaQuery.of(context).size.height * 0.25,
        ),

        // Title
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: _isSearching ? Alignment.centerLeft : Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: _isSearching ? 17 : 20,
              fontWeight: FontWeight.bold,
            ),
            child: Text(Localizer.instance.t('home.follow_players')),
          ),
        ),

        const SizedBox(height: 16),

        // Search input - same element, animates
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _isSearching ? 16 : 32),
          child: GestureDetector(
            onTap: _isSearching ? null : _activateSearch,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: GlassBackground(
                borderRadius: _isSearching ? 10 : 24,
                padding: EdgeInsets.symmetric(
                  horizontal: _isSearching ? 12 : 20,
                  vertical: _isSearching ? 4 : 14,
                ),
                child: _isSearching
                    ? Row(
                        children: [
                          const Icon(Icons.search, color: AppColors.textSecondary, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              style: const TextStyle(color: Colors.white, fontSize: 15),
                              decoration: InputDecoration(
                                hintText: Localizer.instance.t('home.search_player'),
                                hintStyle: const TextStyle(color: AppColors.textSecondary),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                              onChanged: _performSearch,
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                setState(() {
                                  _teamResults = [];
                                  _playerResults = [];
                                });
                              },
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.close, color: AppColors.textSecondary, size: 16),
                              ),
                            ),
                          GestureDetector(
                            onTap: _dismissSearch,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Text(
                                'Done',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search, size: 16, color: AppColors.textSecondary),
                          const SizedBox(width: 8),
                          Text(
                            Localizer.instance.t('home.find_players'),
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),

        // Search results
        if (_isSearching)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _buildPlayerSearchResults(storage),
            ),
          ),
      ],
    );
  }

  Widget _buildPlayerSearchResults(StorageService storage) {
    if (_isSearchLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_searchController.text.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search, size: 32, color: AppColors.textTertiary),
            const SizedBox(height: 12),
            Text(Localizer.instance.t('home.search_players'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
          ],
        ),
      );
    }

    if (_playerResults.isEmpty && _searchController.text.length >= 2) {
      return Center(
        child: Text(Localizer.instance.t('home.no_player_found'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 15)),
      );
    }

    if (_playerResults.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 140 + MediaQuery.of(context).padding.bottom,
      ),
      child: GlassBackground(
        borderRadius: 12,
        child: Column(
          children: [
            for (int i = 0; i < _playerResults.length; i++) ...[
              _buildPlayerSearchResult(
                _playerResults[i],
                storage.followedPlayers.any((p) => p['id'] == _playerResults[i].id),
                storage,
              ),
              if (i < _playerResults.length - 1)
                Divider(height: 1, color: AppColors.navySurfaceLight, indent: 68),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerSearchResult(PlayerSearchResult player, bool isFollowed, StorageService storage) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PlayerDetailView(
            playerName: player.name,
            playerPhotoURL: player.imageURL,
            teamName: player.club,
            playerId: player.id,
          ),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            PlayerPhoto(url: player.imageURL, playerName: player.name, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                  if (player.club.isNotEmpty)
                    Text(player.club, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            FollowButton(
              isFollowing: isFollowed,
              onPressed: () {
                if (isFollowed) {
                  storage.removePlayer(player.id);
                } else {
                  storage.addPlayer({
                    'id': player.id,
                    'name': player.name,
                    'teamName': player.club,
                    if (player.imageURL != null) 'photoUrl': player.imageURL!,
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerRow(Map<String, String> playerData) {
    return GestureDetector(
      onTap: () => _navigateToPlayerDetail(playerData),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            PlayerPhoto(
              url: playerData['photoUrl'],
              playerName: playerData['name'],
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    playerData['name'] ?? '',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (playerData['teamName']?.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(
                      playerData['teamName']!,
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
            const Icon(Icons.chevron_right, size: 10, color: Colors.white),
          ],
        ),
      ),
    );
  }

  Widget _buildAddPlayerButton() {
    return GestureDetector(
      onTap: _activateSearch,
      child: GlassBackground(
        borderRadius: 12,
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add, size: 13, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              Localizer.instance.t('home.add_player'),
              style: const TextStyle(color: AppColors.primary, fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  // ============ HELPERS ============

  String _getRelativeDateLabel(DateTime date) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfDate = DateTime(date.year, date.month, date.day);
    final days = startOfDate.difference(startOfToday).inDays;
    final l = Localizer.instance;

    if (days == 0) return l.t('common.today');
    if (days == 1) return l.t('common.tomorrow');
    return l.t('common.in_days').replaceFirst('%d', days.toString());
  }

  String _getShortDateLabel(DateTime date) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfDate = DateTime(date.year, date.month, date.day);
    final days = startOfDate.difference(startOfToday).inDays;
    final l = Localizer.instance;

    if (days == 0) return l.t('common.today');
    if (days == 1) return l.t('common.tomorrow');

    return DateFormat('d MMM', l.lang.toLowerCase()).format(date);
  }

  String _getTimeString(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  void _navigateToTeamDetail(String sport, String league, String teamId, String teamName) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => TeamDetailView(
          sport: sport,
          league: league,
          teamId: teamId,
          teamName: teamName,
        ),
      ),
    );
  }

  void _navigateToMatchDetail(Game game) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => MatchDetailView(game: game)),
    );
  }

  void _navigateToPlayerDetail(Map<String, String> playerData) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PlayerDetailView(
          playerName: playerData['name'] ?? '',
          playerPhotoURL: playerData['photoUrl'],
          teamName: playerData['teamName'] ?? '',
          playerId: playerData['id'] ?? '',
        ),
      ),
    );
  }
}
