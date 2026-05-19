import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../services/localizer.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/game.dart';
import '../../models/match_detail.dart';
import '../../services/anthropic_service.dart';
import '../../services/espn_service.dart';
import '../../services/sofa_score_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/web_view_sheet.dart';

enum MatchTab { ai, statistics, events, teams, lineups, media }

class MatchDetailView extends StatefulWidget {
  final Game game;
  const MatchDetailView({super.key, required this.game});

  @override
  State<MatchDetailView> createState() => _MatchDetailViewState();
}

class _MatchDetailViewState extends State<MatchDetailView> {
  final _scrollController = ScrollController();
  final _espnService = ESPNService.instance;
  final _sofaScoreService = SofaScoreService.instance;

  MatchTab _selectedTab = MatchTab.statistics;
  bool _isLoading = true;
  double _scrollOffset = 0;

  // Data
  ESPNMatchDetails? _espnDetails;
  int? _sofaScoreEventId;
  MatchStats? _matchStats;
  List<MomentumPoint> _momentum = [];
  List<Shot> _shotMap = [];
  List<MatchIncident> _incidents = [];
  MatchLineups? _lineups;
  MatchPrediction? _prediction;
  bool _isPredictionLoading = false;
  List<MatchMedia> _media = [];
  bool _showKeyEventsOnly = false;

  Timer? _countdownTimer;
  Timer? _liveRefreshTimer;
  Duration _timeUntilMatch = Duration.zero;

  // Live score state (can be updated independently)
  int? _liveHomeScore;
  int? _liveAwayScore;

  double get _expandedHeight => _isUpcoming ? 190 : 280;
  static const double _collapsedHeight = 60;

  bool get _isLive => widget.game.isLive;
  bool get _isFinished => widget.game.isFinal;
  bool get _isUpcoming => widget.game.isScheduled;
  int get _homeScore => _liveHomeScore ?? int.tryParse(widget.game.homeTeam.score ?? '0') ?? 0;
  int get _awayScore => _liveAwayScore ?? int.tryParse(widget.game.awayTeam.score ?? '0') ?? 0;

  List<MatchTab> get _availableTabs {
    if (_isUpcoming) return [MatchTab.ai, MatchTab.teams, MatchTab.media];
    if (_isLive) return [MatchTab.statistics, MatchTab.events, MatchTab.teams, MatchTab.media];
    return [MatchTab.statistics, MatchTab.events, MatchTab.lineups, MatchTab.media];
  }

  double get _collapseProgress {
    final travel = _expandedHeight - _collapsedHeight;
    return (_scrollOffset / travel).clamp(0.0, 1.0);
  }

  String get _countdownText {
    if (_timeUntilMatch.isNegative) return Localizer.instance.t('match.starting_soon');
    final d = _timeUntilMatch.inDays;
    final h = _timeUntilMatch.inHours % 24;
    final m = _timeUntilMatch.inMinutes % 60;
    final s = _timeUntilMatch.inSeconds % 60;
    if (d > 0) return '${d}d ${h}h ${m}m';
    if (h > 0) return '${h}h ${m}m ${s}s';
    return '${m}m ${s}s';
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() => setState(() => _scrollOffset = _scrollController.offset.clamp(0, double.infinity)));
    _selectedTab = _availableTabs.first;
    _timeUntilMatch = widget.game.date.difference(DateTime.now());
    if (_isUpcoming) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _timeUntilMatch = widget.game.date.difference(DateTime.now()));
      });
    }
    // Start live refresh timer for live matches (30-second interval like Swift app)
    if (_isLive) {
      _startLiveRefreshTimer();
    }
    _loadData();
  }

  void _startLiveRefreshTimer() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _isLive) {
        _refreshLiveData();
      }
    });
  }

  Future<void> _refreshLiveData() async {
    // Refresh ESPN data for live score updates
    final details = await _espnService.getMatchDetails(widget.game);
    if (details != null && mounted) {
      setState(() {
        _espnDetails = details;
        _convertESPNData();
      });
    }

    // Also refresh SofaScore data if available
    if (_sofaScoreEventId != null) {
      await Future.wait([
        _loadSofaScoreStats(),
        _loadMomentum(),
        _loadSofaScoreIncidents(),
      ]);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _countdownTimer?.cancel();
    _liveRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    // Load ESPN data first
    _espnDetails = await _espnService.getMatchDetails(widget.game);
    if (_espnDetails != null) _convertESPNData();

    // Try SofaScore for enhanced data
    _sofaScoreEventId = await _sofaScoreService.searchMatch(
      widget.game.homeTeam.name,
      widget.game.awayTeam.name,
      widget.game.date,
    );

    if (_sofaScoreEventId != null) {
      await Future.wait([
        _loadSofaScoreStats(),
        _loadMomentum(),
        _loadShotMap(),
        _loadSofaScoreIncidents(),
        _loadSofaScoreLineups(),
      ]);
    }

    if (_isUpcoming) _loadPrediction();
    _loadMedia();

    if (mounted) setState(() => _isLoading = false);
  }

  void _convertESPNData() {
    if (_espnDetails == null) return;

    // Convert statistics - extract ALL available ESPN stats
    if (_espnDetails!.statistics.isNotEmpty) {
      final raw = <String, ({String home, String away})>{};
      for (final stat in _espnDetails!.statistics) {
        raw[stat.name.toLowerCase()] = (home: stat.homeValue, away: stat.awayValue);
      }

      // Helper to parse int stat by ESPN field name
      ({int home, int away})? intStat(String key) {
        final v = raw[key];
        if (v == null) return null;
        final h = int.tryParse(v.home.replaceAll('%', '').replaceAll(',', '')) ?? 0;
        final a = int.tryParse(v.away.replaceAll('%', '').replaceAll(',', '')) ?? 0;
        return (home: h, away: a);
      }
      ({double home, double away})? doubleStat(String key) {
        final v = raw[key];
        if (v == null) return null;
        final h = double.tryParse(v.home) ?? 0.0;
        final a = double.tryParse(v.away) ?? 0.0;
        return (home: h, away: a);
      }

      // Possession: ESPN uses possessionPct with decimals like "59.8"
      ({int home, int away})? possession;
      final possVal = raw['possessionpct'] ?? raw['possession'];
      if (possVal != null) {
        final h = double.tryParse(possVal.home) ?? 0;
        final a = double.tryParse(possVal.away) ?? 0;
        possession = (home: h.round(), away: a.round());
      }

      // Shots off target = total - on target - blocked (ESPN doesn't have it directly)
      final totalShots = intStat('totalshots');
      final shotsOnTarget = intStat('shotsontarget');
      final blockedShots = intStat('blockedshots');
      ({int home, int away})? shotsOffTarget;
      if (totalShots != null && shotsOnTarget != null) {
        final bh = blockedShots?.home ?? 0;
        final ba = blockedShots?.away ?? 0;
        shotsOffTarget = (home: totalShots.home - shotsOnTarget.home - bh, away: totalShots.away - shotsOnTarget.away - ba);
      }

      _matchStats = MatchStats(
        possession: possession,
        expectedGoals: doubleStat('expectedgoals') ?? doubleStat('xg'),
        totalShots: totalShots,
        shotsOnTarget: shotsOnTarget,
        shotsOffTarget: shotsOffTarget,
        blockedShots: blockedShots,
        cornerKicks: intStat('woncorners') ?? intStat('corners'),
        offsides: intStat('offsides'),
        fouls: intStat('foulscommitted') ?? intStat('fouls'),
        yellowCards: intStat('yellowcards'),
        redCards: intStat('redcards'),
        saves: intStat('saves'),
        passes: intStat('totalpasses'),
        passAccuracy: intStat('accuratepasses'),
        tackles: intStat('effectivetackles') ?? intStat('tackles'),
        interceptions: intStat('interceptions'),
        clearances: intStat('effectiveclearance') ?? intStat('totalclearance'),
        longBalls: intStat('totallongballs'),
        crosses: intStat('totalcrosses'),
        bigChances: intStat('bigchances'),
        dribbles: intStat('dribbles'),
        aerialDuelsWon: intStat('aerialduelswon'),
        groundDuelsWon: intStat('groundduelswon'),
      );
    }

    // Convert events
    if (_espnDetails!.events.isNotEmpty) {
      _incidents = _espnDetails!.events.map((e) => MatchIncident(
        id: e.id,
        minute: e.minute,
        addedTime: e.addedTime != null ? int.tryParse(e.addedTime!) : null,
        type: _mapEventType(e.type),
        isHome: e.isHomeTeam,
        playerName: e.playerName,
        assistName: e.assistName,
        score: e.homeScore != null && e.awayScore != null ? (home: e.homeScore!, away: e.awayScore!) : null,
      )).toList();
    }

    // Use goal scorers if events empty
    if (_incidents.isEmpty && _espnDetails!.goalScorers.isNotEmpty) {
      _incidents = _espnDetails!.goalScorers.map((g) => MatchIncident(
        id: 'goal-${g.minute}',
        minute: g.minute,
        type: IncidentType.goal,
        isHome: g.isHomeTeam,
        playerName: g.playerName,
        assistName: g.assistName,
        score: (home: g.homeScore, away: g.awayScore),
      )).toList();
    }

    // Convert lineups
    if (_espnDetails!.homeLineup != null || _espnDetails!.awayLineup != null) {
      _lineups = MatchLineups(
        home: _espnDetails!.homeLineup != null ? _convertLineup(_espnDetails!.homeLineup!) : TeamLineupData(formation: '', players: [], substitutes: []),
        away: _espnDetails!.awayLineup != null ? _convertLineup(_espnDetails!.awayLineup!) : TeamLineupData(formation: '', players: [], substitutes: []),
      );
    }
  }

  TeamLineupData _convertLineup(ESPNLineup lineup) {
    return TeamLineupData(
      formation: lineup.formation,
      players: lineup.starters.map((p) => LineupPlayer(
        id: int.tryParse(p.id) ?? 0,
        name: p.name,
        shirtNumber: p.jerseyNumber ?? 0,
        position: p.position ?? '',
        photoURL: p.photoURL ?? 'https://a.espncdn.com/combiner/i?img=/i/headshots/nophoto.png',
        isSubstituted: false, goals: 0, assists: 0, yellowCards: 0, redCard: false,
      )).toList(),
      substitutes: lineup.substitutes.map((p) => LineupPlayer(
        id: int.tryParse(p.id) ?? 0,
        name: p.name,
        shirtNumber: p.jerseyNumber ?? 0,
        position: p.position ?? '',
        photoURL: p.photoURL ?? 'https://a.espncdn.com/combiner/i?img=/i/headshots/nophoto.png',
        isSubstituted: false, goals: 0, assists: 0, yellowCards: 0, redCard: false,
      )).toList(),
      coach: lineup.coach,
    );
  }

  IncidentType _mapEventType(String type) {
    switch (type.toLowerCase()) {
      case 'goal': return IncidentType.goal;
      case 'owngoal': return IncidentType.ownGoal;
      case 'penalty': return IncidentType.penalty;
      case 'missedpenalty': return IncidentType.missedPenalty;
      case 'yellowcard': return IncidentType.yellowCard;
      case 'redcard': return IncidentType.redCard;
      case 'secondyellow': return IncidentType.secondYellow;
      case 'substitution': return IncidentType.substitution;
      default: return IncidentType.unknown;
    }
  }

  Future<void> _loadSofaScoreStats() async {
    if (_sofaScoreEventId == null) return;
    try {
      final stats = await _sofaScoreService.getMatchStatisticsParsed(_sofaScoreEventId!);
      if (mounted && stats != null) setState(() => _matchStats = stats);
    } catch (_) {}
  }

  Future<void> _loadMomentum() async {
    if (_sofaScoreEventId == null) return;
    final data = await _sofaScoreService.getMomentumGraph(_sofaScoreEventId!);
    if (mounted && data.isNotEmpty) setState(() => _momentum = data);
  }

  Future<void> _loadShotMap() async {
    if (_sofaScoreEventId == null) return;
    final data = await _sofaScoreService.getShotMap(_sofaScoreEventId!);
    if (mounted && data.isNotEmpty) setState(() => _shotMap = data);
  }

  Future<void> _loadSofaScoreIncidents() async {
    if (_sofaScoreEventId == null) return;
    try {
      final data = await _sofaScoreService.getMatchIncidentsParsed(_sofaScoreEventId!);
      if (mounted && data.isNotEmpty) setState(() => _incidents = data);
    } catch (_) {}
  }

  Future<void> _loadSofaScoreLineups() async {
    if (_sofaScoreEventId == null) return;
    try {
      final data = await _sofaScoreService.getMatchLineupsParsed(_sofaScoreEventId!);
      if (mounted && data != null) setState(() => _lineups = data);
    } catch (_) {}
  }

  Future<void> _loadPrediction() async {
    if (_prediction != null) return;
    setState(() => _isPredictionLoading = true);
    try {
      final p = await AnthropicService.instance.getPrediction(widget.game);
      if (mounted) setState(() { _prediction = p; _isPredictionLoading = false; });
    } catch (_) {
      if (mounted) setState(() => _isPredictionLoading = false);
    }
  }

  void _loadMedia() {
    // Use ESPN media if available
    if (_espnDetails != null && _espnDetails!.media.isNotEmpty) {
      setState(() {
        _media = _espnDetails!.media.map((m) => MatchMedia(
          id: m.id,
          title: m.title,
          thumbnailURL: m.thumbnailURL,
          videoURL: m.videoURL,
          articleURL: m.articleURL,
          source: m.source,
          isVideo: m.isVideo,
        )).toList();
      });
    } else {
      // Fallback: YouTube search only
      final home = widget.game.homeTeam.name;
      final away = widget.game.awayTeam.name;
      setState(() {
        _media = [
          MatchMedia(id: 'yt-1', title: '$home vs $away - Search Highlights', videoURL: 'https://www.youtube.com/results?search_query=${Uri.encodeComponent('$home vs $away highlights')}', source: 'YouTube', isVideo: true),
        ];
      });
    }
  }

  ThemeProvider get _theme => Provider.of<ThemeProvider>(context, listen: false);

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final topPadding = MediaQuery.of(context).padding.top;
    final expandedH = _expandedHeight + topPadding;
    final collapsedH = _collapsedHeight + topPadding;
    final currentH = expandedH - (expandedH - collapsedH) * _collapseProgress;

    return Scaffold(
      body: Stack(
        children: [
          // Background gradient
          Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [_theme.gradientTop, _theme.gradientBottom], begin: Alignment.topCenter, end: Alignment.bottomCenter))),
          // Content
          CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: expandedH + 76)),
              SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 16), sliver: _buildTabContent()),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
          // Hero section
          Positioned(top: 0, left: 0, right: 0, height: currentH, child: _buildHeroSection(topPadding, currentH)),
          // Tab bar
          Positioned(top: currentH, left: 0, right: 0, child: _buildTabBar()),
        ],
      ),
    );
  }

  Widget _buildHeroSection(double topPadding, double currentH) {
    final progress = _collapseProgress;

    return ClipRect(
      child: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: NetworkImage('https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800'),
            fit: BoxFit.cover,
          ),
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // Gradient overlay
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_theme.gradientTop.withValues(alpha: 0.3), _theme.gradientTop.withValues(alpha: 0.7), _theme.gradientTop],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            // Match header (fades on scroll) - SingleChildScrollView absorbs overflow
            Positioned(
              top: topPadding + 50,
              left: 0,
              right: 0,
              bottom: 0,
              child: Opacity(
                opacity: (1 - progress * 1.5).clamp(0.0, 1.0),
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: _buildMatchHeader(),
                ),
              ),
            ),
          // Back button (matching player/team detail style)
          Positioned(
            top: topPadding + 8,
            left: 16,
            child: GestureDetector(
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
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 0.5),
                    ),
                    child: const Icon(Icons.chevron_left, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ),
          ),
          // Collapsed score
          if (progress > 0.5)
            Positioned(
              top: topPadding + 10,
              left: 0,
              right: 0,
              child: Opacity(
                opacity: ((progress - 0.5) * 2).clamp(0.0, 1.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TeamLogo(url: widget.game.homeTeam.logoURL, size: 24),
                    const SizedBox(width: 8),
                    if (_isUpcoming)
                      const Text('VS', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 14))
                    else
                      Text('$_homeScore - $_awayScore', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    TeamLogo(url: widget.game.awayTeam.logoURL, size: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchHeader() {
    final logoSize = _isUpcoming ? 52.0 : 56.0;
    final nameFontSize = _isUpcoming ? 12.0 : 13.0;
    final nameMaxWidth = _isUpcoming ? 90.0 : 100.0;
    final teamSpacing = _isUpcoming ? 6.0 : 8.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Teams and score
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _isUpcoming ? 20 : 16),
          child: Row(
            children: [
              // Home team
              Expanded(
                child: Column(
                  children: [
                    TeamLogo(url: widget.game.homeTeam.logoURL, size: logoSize),
                    SizedBox(height: teamSpacing),
                    SizedBox(
                      width: nameMaxWidth,
                      child: Text(widget.game.homeTeam.name, style: TextStyle(color: Colors.white, fontSize: nameFontSize, fontWeight: FontWeight.w500), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              // Score / VS
              if (_isUpcoming)
                Text('VS', style: const TextStyle(color: Colors.white60, fontSize: 24, fontWeight: FontWeight.w900))
              else
                Column(
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$_homeScore', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.bold)),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('-', style: TextStyle(color: AppColors.textSecondary, fontSize: 28, fontWeight: FontWeight.w500)),
                        ),
                        Text('$_awayScore', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    GlassBackground(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isLive)
                            Container(
                              width: 6, height: 6,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: const BoxDecoration(color: AppColors.liveRed, shape: BoxShape.circle),
                            ),
                          Text(
                            _isLive ? widget.game.statusDetail : Localizer.instance.t('common.ft'),
                            style: TextStyle(color: _isLive ? AppColors.liveRed : AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              // Away team
              Expanded(
                child: Column(
                  children: [
                    TeamLogo(url: widget.game.awayTeam.logoURL, size: logoSize),
                    SizedBox(height: teamSpacing),
                    SizedBox(
                      width: nameMaxWidth,
                      child: Text(widget.game.awayTeam.name, style: TextStyle(color: Colors.white, fontSize: nameFontSize, fontWeight: FontWeight.w500), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Countdown for upcoming
        if (_isUpcoming) ...[
          const SizedBox(height: 12),
          Text(_countdownText, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
        ],
        // Goal scorers timeline
        if (!_isUpcoming && (_isFinished || _isLive)) ...[
          const SizedBox(height: 12),
          _buildGoalScorersTimeline(),
        ],
      ],
    );
  }

  Widget _buildGoalScorersTimeline() {
    final goals = _incidents.where((i) => i.type == IncidentType.goal || i.type == IncidentType.penalty || i.type == IncidentType.ownGoal).toList();
    if (goals.isEmpty) return const SizedBox.shrink();

    goals.sort((a, b) => a.minute.compareTo(b.minute));

    int runningHome = 0;
    int runningAway = 0;
    final rows = <Widget>[];

    for (final goal in goals) {
      if (goal.isHome) runningHome++; else runningAway++;

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              // Home side
              Expanded(
                child: goal.isHome
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text("${goal.minute}'", style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 6),
                          Text(goal.playerName ?? '', style: const TextStyle(color: Colors.white, fontSize: 11), overflow: TextOverflow.ellipsis),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              // Score
              Container(
                width: 50,
                alignment: Alignment.center,
                child: Text('$runningHome - $runningAway', style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              // Away side
              Expanded(
                child: !goal.isHome
                    ? Row(
                        children: [
                          Text(goal.playerName ?? '', style: const TextStyle(color: Colors.white, fontSize: 11), overflow: TextOverflow.ellipsis),
                          const SizedBox(width: 6),
                          Text("${goal.minute}'", style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );

      // Add HT divider after 45'
      if (goal.minute <= 45 && (goals.indexOf(goal) < goals.length - 1) && goals[goals.indexOf(goal) + 1].minute > 45) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('— ${Localizer.instance.t('match.ht')} —', style: TextStyle(color: AppColors.textTertiary, fontSize: 10)),
              ],
            ),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(children: rows),
    );
  }

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: GlassBackground(
        borderRadius: 25,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: _availableTabs.map((tab) {
            final isSelected = _selectedTab == tab;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedTab = tab),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary.withOpacity(0.35) : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    Localizer.instance.t('match.tab_${tab.name}'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: isSelected ? Colors.white : AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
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
      return const SliverToBoxAdapter(child: Center(child: Padding(padding: EdgeInsets.all(60), child: CircularProgressIndicator(color: AppColors.primary))));
    }

    switch (_selectedTab) {
      case MatchTab.ai: return _buildAITab();
      case MatchTab.statistics: return _buildStatisticsTab();
      case MatchTab.events: return _buildEventsTab();
      case MatchTab.teams: return _buildTeamsTab();
      case MatchTab.lineups: return _buildLineupsTab();
      case MatchTab.media: return _buildMediaTab();
    }
  }

  // ============ STATISTICS TAB ============
  Widget _buildStatisticsTab() {
    if (_matchStats == null) {
      return SliverToBoxAdapter(child: _buildEmptyState(Icons.bar_chart, Localizer.instance.t('match.no_stats')));
    }

    final stats = _matchStats!;
    return SliverList(delegate: SliverChildListDelegate([
      // Momentum
      if (_momentum.isNotEmpty) ...[_buildMomentumCard(), const SizedBox(height: 16)],
      // Summary card (like Swift: xG circles + Big Chances + Corners + Offsides + Free Kicks + Throw Ins)
      _buildSummaryCard(stats),
      const SizedBox(height: 16),
      // Shot map
      if (_shotMap.isNotEmpty) ...[_buildShotMapCard(), const SizedBox(height: 16)],
      // Shots section
      _buildStatsSectionCard(Localizer.instance.t('match.shots'), [
        if (stats.totalShots != null) _StatRow(Localizer.instance.t('match.total_shots'), stats.totalShots!.home, stats.totalShots!.away),
        if (stats.shotsOnTarget != null) _StatRow(Localizer.instance.t('match.on_target'), stats.shotsOnTarget!.home, stats.shotsOnTarget!.away),
        if (stats.shotsOffTarget != null) _StatRow(Localizer.instance.t('match.off_target'), stats.shotsOffTarget!.home, stats.shotsOffTarget!.away),
        if (stats.blockedShots != null) _StatRow(Localizer.instance.t('match.blocked'), stats.blockedShots!.home, stats.blockedShots!.away),
      ]),
      const SizedBox(height: 16),
      // Passes section
      _buildStatsSectionCard(Localizer.instance.t('match.passes'), [
        if (stats.passAccuracy != null) _StatRow(Localizer.instance.t('match.pass_accuracy'), stats.passAccuracy!.home, stats.passAccuracy!.away),
        if (stats.passes != null) _StatRow(Localizer.instance.t('match.total_passes'), stats.passes!.home, stats.passes!.away),
        if (stats.longBalls != null) _StatRow(Localizer.instance.t('match.long_balls'), stats.longBalls!.home, stats.longBalls!.away),
        if (stats.crosses != null) _StatRow(Localizer.instance.t('match.crosses'), stats.crosses!.home, stats.crosses!.away),
      ]),
      const SizedBox(height: 16),
      // Defense section
      _buildStatsSectionCard(Localizer.instance.t('match.defense'), [
        if (stats.tackles != null) _StatRow(Localizer.instance.t('match.tackles'), stats.tackles!.home, stats.tackles!.away),
        if (stats.interceptions != null) _StatRow(Localizer.instance.t('match.interceptions'), stats.interceptions!.home, stats.interceptions!.away),
        if (stats.clearances != null) _StatRow(Localizer.instance.t('match.clearances'), stats.clearances!.home, stats.clearances!.away),
        if (stats.fouls != null) _StatRow(Localizer.instance.t('match.fouls_committed'), stats.fouls!.home, stats.fouls!.away),
      ]),
      const SizedBox(height: 16),
      // Duels section
      _buildStatsSectionCard(Localizer.instance.t('match.duels'), [
        if (stats.groundDuelsWon != null) _StatRow(Localizer.instance.t('match.ground_duels_won'), stats.groundDuelsWon!.home, stats.groundDuelsWon!.away),
        if (stats.aerialDuelsWon != null) _StatRow(Localizer.instance.t('match.aerial_duels_won'), stats.aerialDuelsWon!.home, stats.aerialDuelsWon!.away),
        if (stats.dribbles != null) _StatRow(Localizer.instance.t('match.successful_dribbles'), stats.dribbles!.home, stats.dribbles!.away),
      ]),
      const SizedBox(height: 16),
      // Goalkeeper section
      _buildStatsSectionCard(Localizer.instance.t('match.goalkeeper'), [
        if (stats.saves != null) _StatRow(Localizer.instance.t('match.saves'), stats.saves!.home, stats.saves!.away),
        if (stats.goalKicks != null) _StatRow(Localizer.instance.t('match.goal_kicks'), stats.goalKicks!.home, stats.goalKicks!.away),
      ]),
      const SizedBox(height: 16),
      // Discipline section
      _buildStatsSectionCard(Localizer.instance.t('match.discipline'), [
        if (stats.yellowCards != null) _StatRow(Localizer.instance.t('match.yellow_cards'), stats.yellowCards!.home, stats.yellowCards!.away),
        if (stats.redCards != null) _StatRow(Localizer.instance.t('match.red_cards'), stats.redCards!.home, stats.redCards!.away),
      ]),
    ]));
  }

  // Summary card matching Swift layout: team logos header, possession, xG circles, stat rows with dividers
  Widget _buildSummaryCard(MatchStats stats) {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Section header with team logos
          _buildSectionHeader(Localizer.instance.t('match.summary')),
          Divider(height: 1, color: _theme.surfaceLight),
          // Possession
          if (stats.possession != null && (stats.possession!.home > 0 || stats.possession!.away > 0)) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text('${stats.possession!.home}%', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Text(Localizer.instance.t('match.possession'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                      const Spacer(),
                      Text('${stats.possession!.away}%', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      children: [
                        Expanded(flex: stats.possession!.home.clamp(1, 99), child: Container(height: 8, color: Colors.white.withValues(alpha: 0.8))),
                        const SizedBox(width: 2),
                        Expanded(flex: stats.possession!.away.clamp(1, 99), child: Container(height: 8, color: AppColors.primary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // xG circles
          if (stats.expectedGoals != null && (stats.expectedGoals!.home > 0 || stats.expectedGoals!.away > 0)) ...[
            _buildXGRow(stats.expectedGoals!),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // Big Chances
          if (stats.bigChances != null && (stats.bigChances!.home > 0 || stats.bigChances!.away > 0)) ...[
            _buildInlineStatRow(Localizer.instance.t('match.big_chances'), stats.bigChances!.home, stats.bigChances!.away),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // Corners
          if (stats.cornerKicks != null && (stats.cornerKicks!.home > 0 || stats.cornerKicks!.away > 0)) ...[
            _buildInlineStatRow(Localizer.instance.t('match.corners'), stats.cornerKicks!.home, stats.cornerKicks!.away),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // Offsides
          if (stats.offsides != null && (stats.offsides!.home > 0 || stats.offsides!.away > 0)) ...[
            _buildInlineStatRow(Localizer.instance.t('match.offsides'), stats.offsides!.home, stats.offsides!.away),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // Free Kicks
          if (stats.freeKicks != null && (stats.freeKicks!.home > 0 || stats.freeKicks!.away > 0)) ...[
            _buildInlineStatRow(Localizer.instance.t('match.free_kicks'), stats.freeKicks!.home, stats.freeKicks!.away),
            Divider(height: 1, color: _theme.surfaceLight),
          ],
          // Throw Ins
          if (stats.throwIns != null && (stats.throwIns!.home > 0 || stats.throwIns!.away > 0)) ...[
            _buildInlineStatRow(Localizer.instance.t('match.throw_ins'), stats.throwIns!.home, stats.throwIns!.away),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          TeamLogo(url: widget.game.homeTeam.logoURL, size: 20),
          const Spacer(),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          const Spacer(),
          TeamLogo(url: widget.game.awayTeam.logoURL, size: 20),
        ],
      ),
    );
  }

  Widget _buildXGRow(({double home, double away}) xg) {
    final total = xg.home + xg.away;
    final homePct = total > 0 ? xg.home / total : 0.5;
    final awayPct = total > 0 ? xg.away / total : 0.5;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          _buildXGCircle(xg.home, homePct, true),
          const Spacer(),
          Text(Localizer.instance.t('match.xg_label'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 13), textAlign: TextAlign.center),
          const Spacer(),
          _buildXGCircle(xg.away, awayPct, false),
        ],
      ),
    );
  }

  // Inline stat row with number | label | number + progress bars (matching Swift sofaStatRow)
  Widget _buildInlineStatRow(String label, int home, int away) {
    final total = (home + away).clamp(1, 999999);
    final homePct = home / total;
    final awayPct = away / total;
    final homeWins = home > away;
    final awayWins = away > home;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: homeWins ? Colors.white.withValues(alpha: 0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('$home', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: homeWins ? FontWeight.bold : FontWeight.normal)),
              ),
              const Spacer(),
              Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: awayWins ? AppColors.primary.withValues(alpha: 0.3) : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('$away', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: awayWins ? FontWeight.bold : FontWeight.normal)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(builder: (context, constraints) {
            final halfWidth = constraints.maxWidth / 2 - 2;
            return Row(
              children: [
                SizedBox(
                  width: halfWidth,
                  child: Row(
                    children: [
                      const Spacer(),
                      Container(width: halfWidth * homePct, height: 4, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(2))),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: halfWidth,
                  child: Row(
                    children: [
                      Container(width: halfWidth * awayPct, height: 4, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2))),
                      const Spacer(),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  // Stats section card with team logo header and dividers between rows
  Widget _buildStatsSectionCard(String title, List<_StatRow> rows) {
    final validRows = rows.where((r) => r.home > 0 || r.away > 0).toList();
    if (validRows.isEmpty) return const SizedBox.shrink();

    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _buildSectionHeader(title),
          Divider(height: 1, color: _theme.surfaceLight),
          for (var i = 0; i < validRows.length; i++) ...[
            _buildInlineStatRow(validRows[i].label, validRows[i].home, validRows[i].away),
            if (i < validRows.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Divider(height: 1, color: _theme.surfaceLight),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMomentumCard() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                TeamLogo(url: widget.game.homeTeam.logoURL, size: 20),
                const Spacer(),
                Text(Localizer.instance.t('match.momentum'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                const Spacer(),
                TeamLogo(url: widget.game.awayTeam.logoURL, size: 20),
              ],
            ),
          ),
          SizedBox(
            height: 120,
            child: CustomPaint(size: const Size(double.infinity, 120), painter: MomentumPainter(momentum: _momentum, midLineColor: _theme.surfaceLight)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: const [Text("0'", style: TextStyle(color: AppColors.textTertiary, fontSize: 10)), Spacer(), Text("45'", style: TextStyle(color: AppColors.textTertiary, fontSize: 10)), Spacer(), Text("90'", style: TextStyle(color: AppColors.textTertiary, fontSize: 10))]),
          ),
        ],
      ),
    );
  }

  Widget _buildXGCircle(double value, double percent, bool isHome) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 80, height: 80,
              child: CircularProgressIndicator(value: percent, strokeWidth: 8, backgroundColor: _theme.surfaceLight, valueColor: AlwaysStoppedAnimation(isHome ? Colors.white : AppColors.primary), strokeCap: StrokeCap.round),
            ),
            Text(value.toStringAsFixed(2), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        TeamLogo(url: isHome ? widget.game.homeTeam.logoURL : widget.game.awayTeam.logoURL, size: 24),
      ],
    );
  }

  Widget _buildShotMapCard() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                TeamLogo(url: widget.game.homeTeam.logoURL, size: 20),
                const Spacer(),
                Text(Localizer.instance.t('match.shot_map'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                const Spacer(),
                TeamLogo(url: widget.game.awayTeam.logoURL, size: 20),
              ],
            ),
          ),
          Container(
            height: 200,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: CustomPaint(size: const Size(double.infinity, 200), painter: ShotMapPainter(shots: _shotMap)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLegendDot(Colors.green, Localizer.instance.t('match.legend_goal')),
                const SizedBox(width: 16),
                _buildLegendDot(Colors.orange, Localizer.instance.t('match.legend_saved')),
                const SizedBox(width: 16),
                _buildLegendDot(AppColors.textTertiary, Localizer.instance.t('match.legend_missed')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 10)),
      ],
    );
  }

  // ============ EVENTS TAB ============
  Widget _buildEventsTab() {
    if (_incidents.isEmpty) return SliverToBoxAdapter(child: _buildEmptyState(Icons.sports_soccer, Localizer.instance.t('match.no_events')));

    var events = _incidents.where((i) => i.type != IncidentType.periodStart && i.type != IncidentType.periodEnd && i.type != IncidentType.unknown).toList();
    if (_showKeyEventsOnly) events = events.where((i) => i.type == IncidentType.goal || i.type == IncidentType.ownGoal || i.type == IncidentType.penalty || i.type == IncidentType.redCard).toList();

    final firstHalf = events.where((e) => e.minute <= 45).toList()..sort((a, b) => a.minute.compareTo(b.minute));
    final secondHalf = events.where((e) => e.minute > 45).toList()..sort((a, b) => b.minute.compareTo(a.minute));

    return SliverList(delegate: SliverChildListDelegate([
      // Toggle
      GlassBackground(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Text(Localizer.instance.t('match.key_events'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const Spacer(),
            Switch(value: _showKeyEventsOnly, onChanged: (v) => setState(() => _showKeyEventsOnly = v), activeColor: AppColors.primary),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // Events card
      GlassBackground(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            // 2nd Half
            if (secondHalf.isNotEmpty) ...[
              _buildHalfHeader(Localizer.instance.t('match.second_half')),
              ...secondHalf.map((e) => _buildEventRow(e)),
            ],
            // HT divider
            if (firstHalf.isNotEmpty && secondHalf.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                color: _theme.surfaceLight.withValues(alpha: 0.2),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text(Localizer.instance.t('match.ht'), style: const TextStyle(color: AppColors.textTertiary, fontSize: 11)), const SizedBox(width: 8), Text(_getHTScore(), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600))]),
              ),
            // 1st Half
            if (firstHalf.isNotEmpty) ...[
              _buildHalfHeader(Localizer.instance.t('match.first_half')),
              ...firstHalf.map((e) => _buildEventRow(e)),
            ],
          ],
        ),
      ),
    ]));
  }

  String _getHTScore() {
    final goalsAtHT = _incidents.where((i) => (i.type == IncidentType.goal || i.type == IncidentType.penalty || i.type == IncidentType.ownGoal) && i.minute <= 45).toList();
    int h = 0, a = 0;
    for (final g in goalsAtHT) { if (g.isHome) h++; else a++; }
    return '$h - $a';
  }

  Widget _buildHalfHeader(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: _theme.surfaceLight.withOpacity(0.3),
      child: Text(title, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildEventRow(MatchIncident event) {
    IconData icon;
    Color iconColor;
    String title;

    final l = Localizer.instance;
    switch (event.type) {
      case IncidentType.goal: icon = Icons.sports_soccer; iconColor = Colors.white; title = l.t('match.event_goal');
      case IncidentType.ownGoal: icon = Icons.sports_soccer; iconColor = Colors.red; title = l.t('match.event_own_goal');
      case IncidentType.penalty: icon = Icons.sports_soccer; iconColor = AppColors.primary; title = l.t('match.event_penalty');
      case IncidentType.missedPenalty: icon = Icons.close; iconColor = Colors.red; title = l.t('match.event_missed_penalty');
      case IncidentType.yellowCard: icon = Icons.rectangle; iconColor = Colors.yellow; title = l.t('match.event_yellow_card');
      case IncidentType.redCard: icon = Icons.rectangle; iconColor = Colors.red; title = l.t('match.event_red_card');
      case IncidentType.secondYellow: icon = Icons.rectangle; iconColor = Colors.orange; title = l.t('match.event_second_yellow');
      case IncidentType.substitution: icon = Icons.swap_horiz; iconColor = Colors.green; title = l.t('match.event_substitution');
      case IncidentType.varDecision: icon = Icons.tv; iconColor = Colors.blue; title = l.t('match.event_var');
      case IncidentType.injury: icon = Icons.local_hospital; iconColor = Colors.red; title = l.t('match.event_injury');
      default: icon = Icons.circle; iconColor = AppColors.textSecondary; title = l.t('match.event_unknown');
    }

    final minuteText = event.addedTime != null ? "${event.minute}'+${event.addedTime}" : "${event.minute}'";

    return Container(
      padding: const EdgeInsets.only(left: 12, right: 16, top: 12, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Minute
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SizedBox(width: 44, child: Text(minuteText, style: const TextStyle(color: AppColors.textTertiary, fontSize: 11, fontWeight: FontWeight.w500))),
          ),
          // Icon + Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: iconColor, size: 16),
                    const SizedBox(width: 8),
                    Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                    const Spacer(),
                    TeamLogo(url: event.isHome ? widget.game.homeTeam.logoURL : widget.game.awayTeam.logoURL, size: 20),
                  ],
                ),
                if (event.playerName != null && event.type != IncidentType.substitution) ...[
                  const SizedBox(height: 4),
                  Text(event.playerName!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ],
                if (event.assistName != null && (event.type == IncidentType.goal || event.type == IncidentType.penalty)) ...[
                  const SizedBox(height: 2),
                  Text('${Localizer.instance.t('match.assist')}: ${event.assistName}', style: const TextStyle(color: AppColors.textTertiary, fontSize: 11)),
                ],
                if (event.type == IncidentType.substitution) ...[
                  const SizedBox(height: 6),
                  Row(children: [const Icon(Icons.arrow_upward, color: Colors.green, size: 12), const SizedBox(width: 4), Text(event.playerName ?? '', style: const TextStyle(color: Colors.white, fontSize: 12))]),
                  const SizedBox(height: 2),
                  Row(children: [const Icon(Icons.arrow_downward, color: Colors.red, size: 12), const SizedBox(width: 4), Text(event.assistName ?? '', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))]),
                ],
                if (event.score != null && (event.type == IncidentType.goal || event.type == IncidentType.ownGoal || event.type == IncidentType.penalty)) ...[
                  const SizedBox(height: 4),
                  Text('${event.score!.home} - ${event.score!.away}', style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============ TEAMS TAB ============
  Widget _buildTeamsTab() {
    return SliverList(delegate: SliverChildListDelegate([
      _buildMatchInfoCard(),
      const SizedBox(height: 16),
      if (_lineups != null)
        _buildExpectedLineupsSection()
      else if (_isUpcoming)
        _buildLineupsNotAvailableCard(),
    ]));
  }

  Widget _buildLineupsNotAvailableCard() {
    return GlassBackground(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Text(Localizer.instance.t('match.lineups_not_announced'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          Text(Localizer.instance.t('match.lineups_sub'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildMatchInfoCard() {
    return GlassBackground(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Text(Localizer.instance.t('match.match_info'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1)),
              const Spacer(),
              Text(widget.game.leagueName, style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _buildTeamColumn(widget.game.homeTeam, true)),
              Column(
                children: [
                  Text(Localizer.instance.t('common.vs'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(DateFormat('MMM d, yyyy', Localizer.instance.lang).format(widget.game.date), style: const TextStyle(color: AppColors.textSecondary, fontSize: 9)),
                  Text(DateFormat('h:mm a', Localizer.instance.lang).format(widget.game.date), style: const TextStyle(color: AppColors.textSecondary, fontSize: 9)),
                ],
              ),
              Expanded(child: _buildTeamColumn(widget.game.awayTeam, false)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTeamColumn(GameTeam team, bool isHome) {
    return Column(
      children: [
        TeamLogo(url: team.logoURL, size: 64),
        const SizedBox(height: 10),
        Text(team.name, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600), textAlign: TextAlign.center, maxLines: 2),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: isHome ? Colors.white.withOpacity(0.15) : AppColors.primary.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
          child: Text(isHome ? Localizer.instance.t('match.home') : Localizer.instance.t('match.away'), style: TextStyle(color: isHome ? Colors.white70 : AppColors.primary, fontSize: 9, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildExpectedLineupsSection() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Section header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Text(_isLive ? Localizer.instance.t('match.starting_xi') : Localizer.instance.t('match.expected_lineups'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1)),
                const Spacer(),
                if (_isUpcoming)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: _theme.surfaceLight, borderRadius: BorderRadius.circular(12)),
                    child: Text(Localizer.instance.t('match.predicted'), style: const TextStyle(color: AppColors.textTertiary, fontSize: 10)),
                  ),
              ],
            ),
          ),
          // Home team header
          _buildTeamFormationHeader(widget.game.homeTeam, _lineups!.home.formation),
          // Combined pitch with both teams
          Container(
            height: 640,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1a4d2e), Color(0xFF2d6a4f), Color(0xFF1a4d2e)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: CustomPaint(
              painter: FullPitchPainter(),
              child: Column(
                children: [
                  Expanded(child: _buildFlexFormation(_lineups!.home.players, _lineups!.home.formation, true)),
                  Expanded(child: _buildFlexFormation(_lineups!.away.players, _lineups!.away.formation, false)),
                ],
              ),
            ),
          ),
          // Away team header
          _buildTeamFormationHeader(widget.game.awayTeam, _lineups!.away.formation),
        ],
      ),
    );
  }

  // ============ LINEUPS TAB ============
  Widget _buildLineupsTab() {
    if (_lineups == null) return SliverToBoxAdapter(child: _buildEmptyState(Icons.people, Localizer.instance.t('match.no_lineups')));

    return SliverList(delegate: SliverChildListDelegate([
      _buildCombinedFormationView(),
      const SizedBox(height: 16),
      _buildLineupsSubstitutesSection(),
      const SizedBox(height: 16),
      _buildLineupsCoachesSection(),
    ]));
  }

  Widget _buildCombinedFormationView() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _buildTeamFormationHeader(widget.game.homeTeam, _lineups!.home.formation),
          Container(
            height: 640,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1a4d2e), Color(0xFF2d6a4f), Color(0xFF1a4d2e)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: CustomPaint(
              painter: FullPitchPainter(),
              child: Column(
                children: [
                  Expanded(child: _buildFlexFormation(_lineups!.home.players, _lineups!.home.formation, true)),
                  Expanded(child: _buildFlexFormation(_lineups!.away.players, _lineups!.away.formation, false)),
                ],
              ),
            ),
          ),
          _buildTeamFormationHeader(widget.game.awayTeam, _lineups!.away.formation),
        ],
      ),
    );
  }

  Widget _buildTeamFormationHeader(GameTeam team, String formation) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          TeamLogo(url: team.logoURL, size: 24),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(team.name, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(formation, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildFlexFormation(List<LineupPlayer> players, String formation, bool isHome) {
    if (players.isEmpty) return const SizedBox.shrink();

    final rows = formation.split('-').map((s) => int.tryParse(s) ?? 0).toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    final gk = players.first;
    final outfield = players.length > 1 ? players.sublist(1) : <LineupPlayer>[];

    List<List<LineupPlayer>> formationRows = [];
    int idx = 0;
    for (final count in rows) {
      if (count <= 0) continue;
      final end = (idx + count).clamp(0, outfield.length);
      formationRows.add(outfield.sublist(idx, end));
      idx = end;
    }

    final children = <Widget>[];
    if (isHome) {
      children.add(_buildFlexPlayerMarker(gk, isHome));
      for (final row in formationRows) {
        children.add(Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: row.map((p) => _buildFlexPlayerMarker(p, isHome)).toList(),
        ));
      }
    } else {
      for (final row in formationRows.reversed) {
        children.add(Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: row.map((p) => _buildFlexPlayerMarker(p, isHome)).toList(),
        ));
      }
      children.add(_buildFlexPlayerMarker(gk, isHome));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: children,
      ),
    );
  }

  Widget _buildFlexPlayerMarker(LineupPlayer player, bool isHome) {
    Color? ratingColor;
    // Only show rating if it's a meaningful value (> 0)
    if (player.rating != null && player.rating! > 0) {
      final r = player.rating!;
      if (r >= 8.0) {
        ratingColor = const Color(0xFF1e8449);
      } else if (r >= 7.0) {
        ratingColor = const Color(0xFF27ae60);
      } else if (r >= 6.5) {
        ratingColor = const Color(0xFFf39c12);
      } else if (r >= 6.0) {
        ratingColor = const Color(0xFFe67e22);
      } else {
        ratingColor = const Color(0xFFe74c3c);
      }
    }

    return SizedBox(
      width: 52,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (player.goals > 0 || player.yellowCards > 0 || player.redCard)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (player.goals > 0) const Icon(Icons.sports_soccer, color: Colors.white, size: 8),
                if (player.yellowCards > 0) Container(width: 5, height: 7, margin: const EdgeInsets.only(left: 1), color: Colors.yellow),
                if (player.redCard) Container(width: 5, height: 7, margin: const EdgeInsets.only(left: 1), color: Colors.red),
              ],
            )
          else
            const SizedBox(height: 8),
          const SizedBox(height: 2),
          SizedBox(
            width: 40,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isHome ? Colors.white.withValues(alpha: 0.5) : AppColors.primary.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  child: PlayerPhoto(url: player.photoURL, playerName: player.name, size: 33),
                ),
                Positioned(
                  bottom: 0, right: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                    decoration: BoxDecoration(
                      color: isHome ? Colors.black.withValues(alpha: 0.7) : AppColors.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('${player.shirtNumber}', style: const TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.bold)),
                  ),
                ),
                if (ratingColor != null)
                  Positioned(
                    bottom: 0, left: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                      decoration: BoxDecoration(color: ratingColor, borderRadius: BorderRadius.circular(6)),
                      child: Text(player.rating!.toStringAsFixed(1), style: const TextStyle(color: Colors.white, fontSize: 6, fontWeight: FontWeight.bold)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatPlayerLastName(player.name),
            style: const TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  String _formatPlayerLastName(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) return parts.last;
    return name;
  }

  Widget _buildLineupsSubstitutesSection() {
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Text(Localizer.instance.t('match.substitutes'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1)),
          ),
          Divider(height: 1, color: _theme.surfaceLight),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: _lineups!.home.substitutes.asMap().entries.map((entry) => Column(
                      children: [
                        _buildSubstituteRow(entry.value),
                        if (entry.key < _lineups!.home.substitutes.length - 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 58),
                            child: Divider(height: 1, color: _theme.surfaceLight.withValues(alpha: 0.5)),
                          ),
                      ],
                    )).toList(),
                  ),
                ),
                VerticalDivider(width: 1, color: _theme.surfaceLight),
                Expanded(
                  child: Column(
                    children: _lineups!.away.substitutes.asMap().entries.map((entry) => Column(
                      children: [
                        _buildSubstituteRow(entry.value),
                        if (entry.key < _lineups!.away.substitutes.length - 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 58),
                            child: Divider(height: 1, color: _theme.surfaceLight.withValues(alpha: 0.5)),
                          ),
                      ],
                    )).toList(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubstituteRow(LineupPlayer player) {
    Color? ratingColor;
    if (player.rating != null) {
      final r = player.rating!;
      if (r >= 8.0) {
        ratingColor = const Color(0xFF1e8449);
      } else if (r >= 7.0) {
        ratingColor = const Color(0xFF27ae60);
      } else if (r >= 6.5) {
        ratingColor = const Color(0xFFf39c12);
      } else if (r >= 6.0) {
        ratingColor = const Color(0xFFe67e22);
      } else {
        ratingColor = const Color(0xFFe74c3c);
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          PlayerPhoto(url: player.photoURL, playerName: player.name, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${player.shirtNumber}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w500)),
                    const SizedBox(width: 4),
                    Expanded(child: Text(player.name, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(player.position, style: const TextStyle(color: AppColors.textTertiary, fontSize: 10)),
                    if (player.substituteMinute != null) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_upward, color: Colors.green, size: 8),
                      const SizedBox(width: 2),
                      Text("${player.substituteMinute}'", style: const TextStyle(color: Colors.green, fontSize: 10)),
                    ],
                    if (ratingColor != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(color: ratingColor, borderRadius: BorderRadius.circular(4)),
                        child: Text(player.rating!.toStringAsFixed(1), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLineupsCoachesSection() {
    if (_lineups!.home.coach == null && _lineups!.away.coach == null) return const SizedBox.shrink();

    return GlassBackground(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Text(Localizer.instance.t('match.coaches'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1)),
          ),
          Divider(height: 1, color: _theme.surfaceLight),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(child: _buildCoachRow(_lineups!.home.coach, _lineups!.home.coachId, widget.game.homeTeam)),
                  VerticalDivider(width: 16, color: _theme.surfaceLight),
                  Expanded(child: _buildCoachRow(_lineups!.away.coach, _lineups!.away.coachId, widget.game.awayTeam)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoachRow(String? name, int? coachId, GameTeam team) {
    return Row(
      children: [
        ClipOval(
          child: SizedBox(
            width: 36, height: 36,
            child: coachId != null
                ? CachedImage(
                    url: 'https://api.sofascore.app/api/v1/manager/$coachId/image',
                    fit: BoxFit.cover,
                    placeholder: TeamLogo(url: team.logoURL, size: 36),
                  )
                : TeamLogo(url: team.logoURL, size: 36),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(name ?? Localizer.instance.t('match.unknown'), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(Localizer.instance.t('match.manager'), style: const TextStyle(color: AppColors.textTertiary, fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }

  // ============ MEDIA TAB ============
  Widget _buildMediaTab() {
    if (_media.isEmpty) return SliverToBoxAdapter(child: _buildEmptyState(Icons.video_library, Localizer.instance.t('match.no_media')));

    final videos = _media.where((m) => m.isVideo).toList();
    final articles = _media.where((m) => !m.isVideo).toList();

    return SliverList(delegate: SliverChildListDelegate([
      // Featured video
      if (videos.isNotEmpty) ...[
        _buildFeaturedVideoCard(videos.first),
        const SizedBox(height: 16),
      ],
      // More Videos
      if (videos.length > 1) ...[
        Text(Localizer.instance.t('match.more_videos'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ...videos.skip(1).take(6).map((m) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildVerticalMediaCard(m))),
      ],
      // Match News
      if (articles.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(Localizer.instance.t('match.match_news'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        ...articles.take(5).map((m) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildVerticalMediaCard(m))),
      ],
      // Fallback if no categorized media
      if (videos.isEmpty && articles.isEmpty)
        ..._media.map((m) => Padding(padding: const EdgeInsets.only(bottom: 12), child: _buildVerticalMediaCard(m))),
    ]));
  }

  Widget _buildFeaturedVideoCard(MatchMedia media) {
    return GestureDetector(
      onTap: () => _openMedia(media),
      child: GlassBackground(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  height: 200,
                  width: double.infinity,
                  decoration: const BoxDecoration(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                    child: media.thumbnailURL != null ? CachedImage(url: media.thumbnailURL, fit: BoxFit.cover) : Container(color: _theme.surfaceLight),
                  ),
                ),
                Positioned.fill(child: Center(child: Container(width: 60, height: 60, decoration: BoxDecoration(color: Colors.black.withOpacity(0.5), shape: BoxShape.circle), child: const Icon(Icons.play_arrow, color: Colors.white, size: 32)))),
                Positioned(top: 12, left: 12, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(4)), child: Text(Localizer.instance.t('match.highlights'), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)))),
                Positioned(
                  bottom: 12, right: 12,
                  child: GlassBackground(
                    borderRadius: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TeamLogo(url: widget.game.homeTeam.logoURL, size: 20),
                        const SizedBox(width: 8),
                        Text('$_homeScore | $_awayScore', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 8),
                        TeamLogo(url: widget.game.awayTeam.logoURL, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(media.title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(media.source, style: const TextStyle(color: AppColors.primary, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerticalMediaCard(MatchMedia media) {
    return GestureDetector(
      onTap: () => _openMedia(media),
      child: GlassBackground(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  height: 180,
                  width: double.infinity,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: media.thumbnailURL != null
                        ? CachedImage(url: media.thumbnailURL, fit: BoxFit.cover)
                        : Container(
                            color: _theme.surfaceLight,
                            child: Center(
                              child: Icon(
                                media.isVideo ? Icons.play_circle_outline : Icons.article_outlined,
                                color: AppColors.textSecondary,
                                size: 48,
                              ),
                            ),
                          ),
                  ),
                ),
                if (media.isVideo)
                  Positioned.fill(
                    child: Center(
                      child: Container(
                        width: 50, height: 50,
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow, color: Colors.white, size: 24),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(media.title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600), maxLines: 3, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(media.source, style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  void _openMedia(MatchMedia media) {
    final url = media.videoURL ?? media.articleURL;
    if (url != null && url.isNotEmpty) {
      showWebViewSheet(context, media.isVideo ? Localizer.instance.t('match.video') : Localizer.instance.t('match.article'), url);
    }
  }

  // ============ AI TAB ============
  Widget _buildAITab() {
    if (_isPredictionLoading) {
      return SliverToBoxAdapter(child: Center(child: Padding(padding: const EdgeInsets.all(60), child: Column(children: [const CircularProgressIndicator(color: AppColors.primary), const SizedBox(height: 16), Text(Localizer.instance.t('match.generating_analysis'), style: const TextStyle(color: AppColors.textSecondary))]))));
    }

    if (_prediction == null) {
      return SliverToBoxAdapter(child: GlassBackground(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.auto_awesome, color: AppColors.primary, size: 48),
            const SizedBox(height: 12),
            Text(Localizer.instance.t('match.ai_analysis'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(Localizer.instance.t('match.ai_unavailable'), style: const TextStyle(color: AppColors.textSecondary), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadPrediction, style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: AppColors.black), child: Text(Localizer.instance.t('match.try_again'))),
          ],
        ),
      ));
    }

    final p = _prediction!;
    return SliverList(delegate: SliverChildListDelegate([
      // Analysis
      GlassBackground(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Localizer.instance.t('match.analysis'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1)),
            const SizedBox(height: 12),
            Text(p.summary, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.5)),
            const SizedBox(height: 16),
            Row(children: [Text(Localizer.instance.t('match.predicted_score'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)), const Spacer(), Text(p.predictedScore, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))]),
          ],
        ),
      ),
      const SizedBox(height: 16),
      // Win Probability
      GlassBackground(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(Localizer.instance.t('match.win_probability'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1)),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildProbCircle(p.homeWinChance, widget.game.homeTeam, Colors.white),
                _buildProbCircle(p.drawChance, null, AppColors.textSecondary),
                _buildProbCircle(p.awayWinChance, widget.game.awayTeam, AppColors.primary),
              ],
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(
                children: [
                  Expanded(flex: p.homeWinChance.clamp(1, 98), child: Container(height: 6, color: Colors.white.withOpacity(0.8))),
                  Expanded(flex: p.drawChance.clamp(1, 98), child: Container(height: 6, color: AppColors.textSecondary)),
                  Expanded(flex: p.awayWinChance.clamp(1, 98), child: Container(height: 6, color: AppColors.primary)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      // Key Factors
      if (p.keyFactors.isNotEmpty)
        GlassBackground(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(Localizer.instance.t('match.key_factors'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1)),
              const SizedBox(height: 12),
              ...List.generate(p.keyFactors.length.clamp(0, 4), (i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20, height: 20,
                      decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.3), borderRadius: BorderRadius.circular(4)),
                      child: Center(child: Text('${i + 1}', style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.bold))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(p.keyFactors[i], style: const TextStyle(color: Colors.white, fontSize: 13))),
                  ],
                ),
              )),
            ],
          ),
        ),
      const SizedBox(height: 16),
      // Recommendation
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.primary.withOpacity(0.1),
          border: Border.all(color: AppColors.primary.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Localizer.instance.t('match.recommendation'), style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1)),
            const SizedBox(height: 12),
            Text(p.recommendation, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Center(child: Text(Localizer.instance.t('match.ai_disclaimer'), style: const TextStyle(color: AppColors.textTertiary, fontSize: 10))),
    ]));
  }

  Widget _buildProbCircle(int prob, GameTeam? team, Color color) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(width: 70, height: 70, child: CircularProgressIndicator(value: prob / 100, strokeWidth: 6, backgroundColor: _theme.surfaceLight, valueColor: AlwaysStoppedAnimation(color), strokeCap: StrokeCap.round)),
            Text('$prob%', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        if (team != null) TeamLogo(url: team.logoURL, size: 24) else Text(Localizer.instance.t('match.draw'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
      ],
    );
  }

  Widget _buildEmptyState(IconData icon, String message) {
    return GlassBackground(padding: const EdgeInsets.all(40), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, color: AppColors.textSecondary, size: 48), const SizedBox(height: 12), Text(message, style: const TextStyle(color: AppColors.textSecondary), textAlign: TextAlign.center)]));
  }
}

// ============ HELPER CLASSES ============
class _StatRow {
  final String label;
  final int home;
  final int away;
  _StatRow(this.label, this.home, this.away);
}

// ============ CUSTOM PAINTERS ============
class MomentumPainter extends CustomPainter {
  final List<MomentumPoint> momentum;
  final Color midLineColor;
  MomentumPainter({required this.momentum, required this.midLineColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (momentum.isEmpty) return;
    final midY = size.height / 2;
    canvas.drawLine(Offset(16, midY), Offset(size.width - 16, midY), Paint()..color = midLineColor..strokeWidth = 1);

    final sorted = List<MomentumPoint>.from(momentum)..sort((a, b) => a.minute.compareTo(b.minute));
    final maxMin = sorted.map((p) => p.minute).reduce(math.max);
    final xScale = (size.width - 32) / math.max(maxMin, 90);
    final yScale = (size.height - 40) / 200;

    final path = Path();
    final fillPath = Path();
    for (var i = 0; i < sorted.length; i++) {
      final x = 16 + sorted[i].minute * xScale;
      final y = midY - sorted[i].value * yScale;
      if (i == 0) { path.moveTo(x, y); fillPath.moveTo(x, midY); fillPath.lineTo(x, y); } else { path.lineTo(x, y); fillPath.lineTo(x, y); }
    }
    if (sorted.isNotEmpty) { fillPath.lineTo(16 + sorted.last.minute * xScale, midY); fillPath.close(); }

    canvas.drawPath(fillPath, Paint()..shader = const LinearGradient(colors: [Color(0x26FFFFFF), Color(0x26D7B300)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Rect.fromLTWH(0, 0, size.width, size.height)));
    canvas.drawPath(path, Paint()..shader = const LinearGradient(colors: [Color(0xCCFFFFFF), Color(0xFFD7B300)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Rect.fromLTWH(0, 0, size.width, size.height))..style = PaintingStyle.stroke..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant MomentumPainter old) => old.momentum != momentum;
}

class ShotMapPainter extends CustomPainter {
  final List<Shot> shots;
  ShotMapPainter({required this.shots});

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = Paint()..color = const Color(0xFF1a4d2e);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, size.height), const Radius.circular(8)), pitch);

    final mark = Paint()..color = const Color(0x4DFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), mark);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), 20, mark);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.25, 0, size.width * 0.5, size.height * 0.2), mark);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.25, size.height * 0.8, size.width * 0.5, size.height * 0.2), mark);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.44, 0, size.width * 0.12, 3), Paint()..color = const Color(0x80FFFFFF));
    canvas.drawRect(Rect.fromLTWH(size.width * 0.44, size.height - 3, size.width * 0.12, 3), Paint()..color = const Color(0x80FFFFFF));

    for (final shot in shots) {
      Color color;
      switch (shot.shotType.toLowerCase()) { case 'goal': color = Colors.green; case 'saved': color = Colors.orange; case 'blocked': color = Colors.blue; default: color = AppColors.textTertiary; }
      double shotSize = 8; if (shot.xG != null) shotSize = 6 + shot.xG! * 10; if (shot.shotType.toLowerCase() == 'goal') shotSize = 12;
      final x = shot.isHome ? size.width * shot.x / 100 : size.width * (100 - shot.x) / 100;
      final y = shot.isHome ? size.height * shot.y / 100 : size.height * (100 - shot.y) / 100;
      canvas.drawCircle(Offset(x, y), shotSize / 2, Paint()..color = color);
      canvas.drawCircle(Offset(x, y), shotSize / 2, Paint()..color = shot.isHome ? const Color(0xB3FFFFFF) : const Color(0xB3D7B300)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(covariant ShotMapPainter old) => old.shots != shots;
}

class FullPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final mark = Paint()..color = const Color(0x4DFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1;

    // Center line
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), mark);
    // Center circle
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), 30, mark);

    // Top penalty area
    canvas.drawRect(Rect.fromLTWH(size.width * 0.15, 0, size.width * 0.7, size.height * 0.15), mark);
    // Top six-yard box
    canvas.drawRect(Rect.fromLTWH(size.width * 0.3, 0, size.width * 0.4, size.height * 0.06), mark);
    // Top goal
    canvas.drawRect(Rect.fromLTWH(size.width * 0.4, 0, size.width * 0.2, 3), Paint()..color = const Color(0x80FFFFFF));

    // Bottom penalty area
    canvas.drawRect(Rect.fromLTWH(size.width * 0.15, size.height * 0.85, size.width * 0.7, size.height * 0.15), mark);
    // Bottom six-yard box
    canvas.drawRect(Rect.fromLTWH(size.width * 0.3, size.height * 0.94, size.width * 0.4, size.height * 0.06), mark);
    // Bottom goal
    canvas.drawRect(Rect.fromLTWH(size.width * 0.4, size.height - 3, size.width * 0.2, 3), Paint()..color = const Color(0x80FFFFFF));
  }

  @override
  bool shouldRepaint(covariant FullPitchPainter old) => false;
}
