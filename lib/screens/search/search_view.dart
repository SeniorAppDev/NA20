import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/team.dart';
import '../../models/sport_league.dart';
import '../../models/transfer.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../services/search_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/country_flag.dart';
import '../team_detail/team_detail_view.dart';
import '../league_detail/league_detail_view.dart';
import '../player_detail/player_detail_view.dart';

enum SearchCategory { teams, leagues, players }

class SearchView extends StatefulWidget {
  const SearchView({super.key});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final _searchController = TextEditingController();
  final _searchService = SearchService.instance;
  SearchCategory _selectedCategory = SearchCategory.teams;
  SportLeague? _selectedLeagueFilter;

  List<Team> _teamResults = [];
  List<SportLeague> _leagueResults = [];
  List<PlayerSearchResult> _playerResults = [];
  bool _isSearching = false;
  bool _hasLoadedTeams = false;

  @override
  void initState() {
    super.initState();
    _loadInitialTeams();
  }

  Future<void> _loadInitialTeams() async {
    setState(() => _isSearching = true);
    final teams = await _searchService.searchTeams('', filterLeague: _selectedLeagueFilter);
    if (mounted) {
      setState(() {
        _teamResults = teams;
        _isSearching = false;
        _hasLoadedTeams = true;
      });
    }
  }

  Future<void> _loadInitialPlayers() async {
    setState(() => _isSearching = true);
    final players = await _searchService.getInitialPlayers();
    if (mounted) {
      setState(() {
        _playerResults = players;
        _isSearching = false;
      });
    }
  }

  Future<void> _search(String query) async {
    setState(() => _isSearching = true);

    switch (_selectedCategory) {
      case SearchCategory.teams:
        final results = await _searchService.searchTeams(query, filterLeague: _selectedLeagueFilter);
        if (mounted) setState(() => _teamResults = results);
        break;
      case SearchCategory.leagues:
        final results = await _searchService.searchLeagues(query);
        if (mounted) setState(() => _leagueResults = results);
        break;
      case SearchCategory.players:
        if (query.isEmpty) {
          // Load initial popular players when search is cleared
          _loadInitialPlayers();
          return;
        } else if (query.length >= 3) {
          final results = await _searchService.searchPlayers(query);
          if (mounted) setState(() => _playerResults = results);
        }
        // For 1-2 characters, keep current results and show hint in UI
        break;
    }

    if (mounted) setState(() => _isSearching = false);
  }

  void _onCategoryChanged(SearchCategory category) {
    setState(() {
      _selectedCategory = category;
      _searchController.clear();
      _teamResults = [];
      _leagueResults = [];
      _playerResults = [];
    });
    if (category == SearchCategory.leagues) {
      _search('');
    } else if (category == SearchCategory.teams) {
      _loadInitialTeams();
    } else if (category == SearchCategory.players) {
      _loadInitialPlayers();
    }
  }

  void _onLeagueFilterChanged(SportLeague? league) {
    setState(() => _selectedLeagueFilter = league);
    _loadInitialTeams();
  }

  String get _searchPlaceholder {
    final l = Localizer.instance;
    switch (_selectedCategory) {
      case SearchCategory.teams:
        return l.t('search.search_teams');
      case SearchCategory.leagues:
        return l.t('search.search_leagues');
      case SearchCategory.players:
        return l.t('search.search_players');
    }
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    return SafeArea(
      child: Column(
        children: [
          const SizedBox(height: 12),
          // Category picker (segmented control style)
          _buildCategoryPicker(),
          // League filter chips (only for teams)
          if (_selectedCategory == SearchCategory.teams) _buildLeagueFilterChips(),
          // Search bar
          _buildSearchBar(),
          // Results
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _buildResults(),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPicker() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GlassBackground(
        borderRadius: 25,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: SearchCategory.values.map((category) {
            final isSelected = _selectedCategory == category;
            final l = Localizer.instance;
            String label;
            switch (category) {
              case SearchCategory.teams:
                label = l.t('search.teams');
              case SearchCategory.leagues:
                label = l.t('search.leagues');
              case SearchCategory.players:
                label = l.t('search.players');
            }
            return Expanded(
              child: GestureDetector(
                onTap: () => _onCategoryChanged(category),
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
    );
  }

  Widget _buildLeagueFilterChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SizedBox(
        height: 34,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            _buildFilterChip(null, Localizer.instance.t('search.all')),
            ...SupportedLeagues.top5.map((league) => _buildFilterChip(league, league.shortName)),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(SportLeague? league, String label) {
    final isSelected = _selectedLeagueFilter == league;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => _onLeagueFilterChanged(league),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.navySurfaceLight,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, _selectedCategory == SearchCategory.teams ? 0 : 12, 16, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 0.5),
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: AppColors.textSecondary, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: _search,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: _searchPlaceholder,
                  hintStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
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
                  _search('');
                },
                child: Icon(Icons.cancel, color: AppColors.textSecondary, size: 18),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults() {
    switch (_selectedCategory) {
      case SearchCategory.teams:
        return _buildTeamResults();
      case SearchCategory.leagues:
        return _buildLeagueResults();
      case SearchCategory.players:
        return _buildPlayerResults();
    }
  }

  Widget _buildTeamResults() {
    final storage = context.watch<StorageService>();

    if (_teamResults.isEmpty && _hasLoadedTeams) {
      return _buildEmptyState(Icons.sports_soccer, Localizer.instance.t('search.no_teams'));
    }

    // Filter results by search text
    final filteredTeams = _searchController.text.isEmpty
        ? _teamResults
        : _teamResults.where((t) =>
            t.displayName.toLowerCase().contains(_searchController.text.toLowerCase()) ||
            t.name.toLowerCase().contains(_searchController.text.toLowerCase())).toList();

    if (filteredTeams.isEmpty && _hasLoadedTeams) {
      return _buildEmptyState(Icons.sports_soccer, Localizer.instance.t('search.no_teams'));
    }

    return ListView(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 140),
      children: [
        GlassBackground(
          borderRadius: 12,
          padding: EdgeInsets.zero,
          child: Column(
            children: List.generate(filteredTeams.length, (index) {
              final team = filteredTeams[index];
              final isFollowing = storage.isTeamFollowed(team.id);
              final leagueInfo = SupportedLeagues.all.where((l) => l.league == team.league).firstOrNull;

              return Column(
                children: [
                  _TeamRow(
                    team: team,
                    country: leagueInfo?.country ?? '',
                    isFollowing: isFollowing,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TeamDetailView(
                          sport: team.sport,
                          league: team.league,
                          teamId: team.id,
                          teamName: team.displayName,
                          teamLogoURL: team.logoURL,
                        ),
                      ),
                    ),
                    onFollowTap: () {
                      if (isFollowing) {
                        storage.removeTeam(team.id);
                      } else {
                        storage.addTeam(team.toStorageDict());
                      }
                    },
                  ),
                  if (index < filteredTeams.length - 1)
                    Divider(
                      height: 1,
                      color: AppColors.navySurfaceLight,
                      indent: 60,
                    ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildLeagueResults() {
    final storage = context.watch<StorageService>();

    // Filter results by search text
    final filteredLeagues = _searchController.text.isEmpty
        ? _leagueResults
        : _leagueResults.where((l) =>
            l.displayName.toLowerCase().contains(_searchController.text.toLowerCase()) ||
            l.country.toLowerCase().contains(_searchController.text.toLowerCase())).toList();

    if (filteredLeagues.isEmpty) {
      return _buildEmptyState(Icons.emoji_events, Localizer.instance.t('search.no_leagues'));
    }

    return ListView(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 140),
      children: [
        GlassBackground(
          borderRadius: 12,
          padding: EdgeInsets.zero,
          child: Column(
            children: List.generate(filteredLeagues.length, (index) {
              final league = filteredLeagues[index];
              final leagueKey = '${league.sport}/${league.league}';
              final isFollowing = storage.isLeagueFollowed(leagueKey);

              return Column(
                children: [
                  _LeagueRow(
                    league: league,
                    isFollowing: isFollowing,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LeagueDetailView(
                          sport: league.sport,
                          league: league.league,
                          name: league.displayName,
                          logoURL: null,
                        ),
                      ),
                    ),
                    onFollowTap: () {
                      if (isFollowing) {
                        storage.unfollowLeague(leagueKey);
                      } else {
                        storage.followLeague(leagueKey);
                      }
                    },
                  ),
                  if (index < filteredLeagues.length - 1)
                    Divider(
                      height: 1,
                      color: AppColors.navySurfaceLight,
                      indent: 60,
                    ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerResults() {
    final storage = context.watch<StorageService>();

    // Show hint only when typing 1-2 characters (not empty, not 3+)
    if (_searchController.text.isNotEmpty && _searchController.text.length < 3) {
      return _buildEmptyState(Icons.search, Localizer.instance.t('search.type_3_chars'));
    }

    if (_playerResults.isEmpty) {
      return _buildEmptyState(Icons.person, Localizer.instance.t('search.no_players'));
    }

    return ListView(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 140),
      children: [
        GlassBackground(
          borderRadius: 12,
          padding: EdgeInsets.zero,
          child: Column(
            children: List.generate(_playerResults.length, (index) {
              final player = _playerResults[index];
              final isFollowing = storage.isPlayerFollowed(player.id);

              return Column(
                children: [
                  _PlayerRow(
                    player: player,
                    isFollowing: isFollowing,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlayerDetailView(
                          playerName: player.name,
                          playerPhotoURL: player.imageURL,
                          teamName: player.club,
                          teamLogoURL: null,
                        ),
                      ),
                    ),
                    onFollowTap: () {
                      if (isFollowing) {
                        storage.removePlayer(player.id);
                      } else {
                        storage.addPlayer({
                          'id': player.id,
                          'name': player.name,
                          'club': player.club,
                          'imageURL': player.imageURL ?? '',
                        });
                      }
                    },
                  ),
                  if (index < _playerResults.length - 1)
                    Divider(
                      height: 1,
                      color: AppColors.navySurfaceLight,
                      indent: 68,
                    ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: AppColors.textTertiary, size: 36),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}

// MARK: - Team Row
class _TeamRow extends StatelessWidget {
  final Team team;
  final String country;
  final bool isFollowing;
  final VoidCallback onTap;
  final VoidCallback onFollowTap;

  const _TeamRow({
    required this.team,
    required this.country,
    required this.isFollowing,
    required this.onTap,
    required this.onFollowTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Team logo
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 36,
                height: 36,
                color: AppColors.navySurfaceLight,
                child: team.logoURL != null
                    ? CachedImage(url: team.logoURL, fit: BoxFit.contain)
                    : const Icon(Icons.sports_soccer, color: AppColors.textSecondary, size: 18),
              ),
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
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (country.isNotEmpty) ...[
                        CountryFlagWidget(country: country, size: 14),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        country.isNotEmpty ? country : (team.venue ?? ''),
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
            // Chevron
            const Icon(Icons.chevron_right, color: AppColors.textSecondary, size: 18),
            const SizedBox(width: 8),
            // Follow button
            _FollowButton(isFollowing: isFollowing, onTap: onFollowTap),
          ],
        ),
      ),
    );
  }
}

// MARK: - League Row
class _LeagueRow extends StatelessWidget {
  final SportLeague league;
  final bool isFollowing;
  final VoidCallback onTap;
  final VoidCallback onFollowTap;

  const _LeagueRow({
    required this.league,
    required this.isFollowing,
    required this.onTap,
    required this.onFollowTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // League flag
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 36,
                height: 36,
                color: AppColors.navySurfaceLight,
                child: CountryFlagWidget(country: league.country, size: 24),
              ),
            ),
            const SizedBox(width: 12),
            // League name + country
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    league.displayName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    league.country,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // Chevron
            const Icon(Icons.chevron_right, color: AppColors.textTertiary, size: 18),
            const SizedBox(width: 8),
            // Follow button
            _FollowButton(isFollowing: isFollowing, onTap: onFollowTap),
          ],
        ),
      ),
    );
  }
}

// MARK: - Player Row
class _PlayerRow extends StatelessWidget {
  final PlayerSearchResult player;
  final bool isFollowing;
  final VoidCallback onTap;
  final VoidCallback onFollowTap;

  const _PlayerRow({
    required this.player,
    required this.isFollowing,
    required this.onTap,
    required this.onFollowTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Player photo
            PlayerPhoto(url: player.imageURL, size: 44),
            const SizedBox(width: 12),
            // Player name + club
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    player.club,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // Chevron
            const Icon(Icons.chevron_right, color: AppColors.textSecondary, size: 18),
            const SizedBox(width: 8),
            // Follow button
            _FollowButton(isFollowing: isFollowing, onTap: onFollowTap),
          ],
        ),
      ),
    );
  }
}

// MARK: - Follow Button
class _FollowButton extends StatelessWidget {
  final bool isFollowing;
  final VoidCallback onTap;

  const _FollowButton({required this.isFollowing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: isFollowing ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        child: Text(
          isFollowing ? Localizer.instance.t('common.following') : Localizer.instance.t('common.follow'),
          style: TextStyle(
            color: isFollowing ? AppColors.navyDark : Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
