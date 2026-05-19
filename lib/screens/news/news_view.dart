import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/article.dart';
import '../../models/transfer.dart';
import '../../services/espn_api_service.dart';
import '../../services/storage_service.dart';
import '../../services/localizer.dart';
import '../../services/transfermarkt_service.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/news_detail_sheet.dart';

class NewsView extends StatefulWidget {
  const NewsView({super.key});

  @override
  State<NewsView> createState() => _NewsViewState();
}

class _NewsViewState extends State<NewsView> {
  int _selectedSegment = 0; // 0 = News, 1 = Transfers
  int _selectedFilter = 0; // 0 = All, 1 = My Teams, 2 = My Competitions, 3 = My Players
  int _transferSubTab = 0; // 0 = Top Transfers, 1 = Latest News
  List<Article> _articles = [];
  List<Transfer> _transfers = [];
  List<TransferNews> _transferNews = [];
  bool _isLoadingNews = false;
  bool _isLoadingTransfers = false;

  final ScrollController _newsScrollController = ScrollController();
  final ScrollController _transfersScrollController = ScrollController();
  double _scrollOffset = 0;

  @override
  void initState() {
    super.initState();
    _loadNews();
    _newsScrollController.addListener(_onNewsScroll);
    _transfersScrollController.addListener(_onTransfersScroll);
  }

  @override
  void dispose() {
    _newsScrollController.dispose();
    _transfersScrollController.dispose();
    super.dispose();
  }

  void _onNewsScroll() {
    setState(() => _scrollOffset = _newsScrollController.offset);
  }

  void _onTransfersScroll() {
    setState(() => _scrollOffset = _transfersScrollController.offset);
  }

  List<Article> get _filteredArticles {
    if (_selectedFilter == 0) return _articles;

    final storage = context.read<StorageService>();

    switch (_selectedFilter) {
      case 1: // My Teams
        final teamNames = storage.followedTeams
            .map((t) => t['displayName'] ?? t['name'] ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
        if (teamNames.isEmpty) return [];
        return _articles.where((article) {
          final text = '${article.headline} ${article.description}'.toLowerCase();
          return teamNames.any((name) => text.contains(name.toLowerCase()));
        }).toList();
      case 2: // My Competitions
        final teamLeagues = storage.followedTeams.map((t) {
          final sport = t['sport'] ?? '';
          final league = t['league'] ?? '';
          return '$sport/$league';
        }).toSet();
        if (teamLeagues.isEmpty) return [];
        return _articles.where((article) {
          return teamLeagues.contains('${article.sport}/${article.league}');
        }).toList();
      case 3: // My Players
        final playerNames = storage.followedPlayers
            .map((p) => p['name'] ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
        if (playerNames.isEmpty) return [];
        return _articles.where((article) {
          final text = '${article.headline} ${article.description}'.toLowerCase();
          return playerNames.any((name) => text.contains(name.toLowerCase()));
        }).toList();
      default:
        return _articles;
    }
  }

  Future<void> _loadNews() async {
    setState(() => _isLoadingNews = true);

    final articles = await ESPNAPIService.instance.getAllSportsNews();

    if (mounted) {
      setState(() {
        _articles = articles;
        _isLoadingNews = false;
      });
    }
  }

  Future<void> _loadTransfers() async {
    setState(() => _isLoadingTransfers = true);

    // Load both transfers and transfer news in parallel
    final results = await Future.wait([
      TransferMarktService.instance.getLatestTransfers(),
      TransferMarktService.instance.getTransferNews(),
    ]);

    if (mounted) {
      setState(() {
        _transfers = results[0] as List<Transfer>;
        _transferNews = results[1] as List<TransferNews>;
        _isLoadingTransfers = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Column(
            children: [
              // Segmented control
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: SegmentedControl<int>(
                  segments: const [0, 1],
                  selected: _selectedSegment,
                  labelBuilder: (segment) => segment == 0 ? Localizer.instance.t('news.title') : Localizer.instance.t('news.transfers'),
                  onChanged: (value) {
                    setState(() {
                      _selectedSegment = value;
                      _scrollOffset = 0;
                    });
                    if (value == 1 && _transfers.isEmpty) {
                      _loadTransfers();
                    }
                  },
                ),
              ),
              // Filter chips (only for News tab)
              if (_selectedSegment == 0)
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _buildFilterChip(0, Localizer.instance.t('news.all')),
                      _buildFilterChip(1, Localizer.instance.t('news.my_teams')),
                      _buildFilterChip(2, Localizer.instance.t('news.my_competitions')),
                      _buildFilterChip(3, Localizer.instance.t('news.my_players')),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              // Content
              Expanded(
                child: _selectedSegment == 0 ? _buildNewsTab() : _buildTransfersTab(),
              ),
            ],
          ),
          // Gradient fade overlay - only visible when scrolling
          Positioned(
            top: _selectedSegment == 0 ? 100 : 112, // 56 (segment) + 44 (sub-tabs) + 12 (spacing)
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
                        theme.gradientTop,
                        theme.gradientTop.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isSelected = _selectedFilter == index;
    final theme = context.watch<ThemeProvider>();

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilter = index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : theme.chipBackground,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? AppColors.black : AppColors.textPrimary,
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNewsTab() {
    final storage = context.watch<StorageService>();

    if (_isLoadingNews && _articles.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_articles.isEmpty) {
      return Center(
        child: Text(Localizer.instance.t('news.no_available'), style: const TextStyle(color: AppColors.textSecondary)),
      );
    }

    final articles = _filteredArticles;

    // Empty state for filters
    if (articles.isEmpty && _selectedFilter != 0) {
      String message;
      IconData icon;
      final l = Localizer.instance;
      switch (_selectedFilter) {
        case 1:
          icon = Icons.people;
          message = storage.followedTeams.isEmpty
              ? l.t('news.follow_teams_news')
              : l.t('news.no_team_news');
          break;
        case 2:
          icon = Icons.emoji_events;
          message = storage.followedTeams.isEmpty
              ? l.t('news.follow_competitions')
              : l.t('news.no_competition_news');
          break;
        case 3:
          icon = Icons.person;
          message = storage.followedPlayers.isEmpty
              ? l.t('news.follow_players_news')
              : l.t('news.no_player_news');
          break;
        default:
          icon = Icons.newspaper;
          message = l.t('news.no_available');
      }
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: AppColors.textSecondary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(
              message,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 15),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadNews,
      color: AppColors.primary,
      child: ListView.builder(
        controller: _newsScrollController,
        padding: const EdgeInsets.only(left: 16, right: 16, bottom: 140),
        itemCount: articles.length,
        itemBuilder: (context, index) => _buildArticleCard(articles[index]),
      ),
    );
  }

  Widget _buildArticleCard(Article article) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _showArticleDetail(article),
        child: GlassBackground(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (article.imageURL != null)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: CachedImage(
                    url: article.imageURL,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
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
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _getSourceColor(article),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _getSourceName(article),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (article.timeAgo.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          const Text(
                            '·',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            article.timeAgo,
                            style: const TextStyle(
                              color: AppColors.textTertiary,
                              fontSize: 12,
                            ),
                          ),
                        ],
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
  }

  String _getSourceName(Article article) {
    if (article.linkURL != null) {
      final uri = Uri.tryParse(article.linkURL!);
      if (uri != null && uri.host.isNotEmpty) {
        var host = uri.host;
        if (host.startsWith('www.')) {
          host = host.substring(4);
        }
        return host;
      }
    }
    return 'espn.com';
  }

  Color _getSourceColor(Article article) {
    final key = '${article.sport}${article.league}'.toLowerCase();
    if (key.contains('eng.1')) return const Color(0xFF3D195B); // Premier League
    if (key.contains('esp.1')) return const Color(0xFFE85D04); // La Liga
    if (key.contains('ita.1')) return const Color(0xFF024494); // Serie A
    if (key.contains('ger.1')) return const Color(0xFFD20515); // Bundesliga
    if (key.contains('fra.1')) return const Color(0xFF091C3E); // Ligue 1
    if (key.contains('uefa.champions')) return const Color(0xFF0B1560);
    if (key.contains('uefa.europa')) return const Color(0xFFF37920);
    return const Color(0xFFCC0000); // ESPN red
  }

  void _showArticleDetail(Article article) {
    showNewsDetailSheet(context, article);
  }

  Widget _buildTransfersTab() {
    return Column(
      children: [
        // Sticky sub-tabs: Top Transfers | Latest News
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _buildTransferSubTabs(),
        ),
        const SizedBox(height: 14),
        // Content (includes highlight cards that scroll with content)
        Expanded(
          child: _buildTransfersContent(),
        ),
      ],
    );
  }

  Widget _buildTransferHighlightCarousel() {
    if (_transfers.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: 180,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _transfers.length > 6 ? 6 : _transfers.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _TransferHighlightCard(transfer: _transfers[index]),
            ),
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildTransferSubTabs() {
    final theme = context.watch<ThemeProvider>();

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _transferSubTab = 0),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: _transferSubTab == 0 ? AppColors.primary : theme.chipBackground,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Top Transfers',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _transferSubTab == 0 ? AppColors.black : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _transferSubTab = 1),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: _transferSubTab == 1 ? AppColors.primary : theme.chipBackground,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Latest News',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _transferSubTab == 1 ? AppColors.black : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTransfersContent() {
    if (_isLoadingTransfers) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 16),
            Text(
              'Loading transfers...',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_transferSubTab == 0) {
      // Top Transfers
      if (_transfers.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.swap_horiz, size: 40, color: AppColors.textSecondary),
              const SizedBox(height: 16),
              Text(Localizer.instance.t('news.no_transfers'), style: const TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _loadTransfers,
        color: AppColors.primary,
        child: ListView.builder(
          controller: _transfersScrollController,
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: _transfers.length + 1, // +1 for highlight carousel
          itemBuilder: (context, index) {
            if (index == 0) {
              return _buildTransferHighlightCarousel();
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildTransferCard(_transfers[index - 1]),
            );
          },
        ),
      );
    } else {
      // Latest News
      if (_transferNews.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.newspaper, size: 40, color: AppColors.textSecondary),
              const SizedBox(height: 16),
              Text(Localizer.instance.t('news.no_transfer_news'), style: const TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _loadTransfers,
        color: AppColors.primary,
        child: ListView.builder(
          controller: _transfersScrollController,
          padding: const EdgeInsets.only(bottom: 140),
          itemCount: _transferNews.length + 1, // +1 for highlight carousel
          itemBuilder: (context, index) {
            if (index == 0) {
              return _buildTransferHighlightCarousel();
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _TransferNewsCard(news: _transferNews[index - 1]),
            );
          },
        ),
      );
    }
  }

  Widget _buildTransferCard(Transfer transfer) {
    final theme = context.watch<ThemeProvider>();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassBackground(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with type badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _getTransferTypeColor(transfer.transferType).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getTransferTypeIcon(transfer.transferType),
                        size: 11,
                        color: _getTransferTypeColor(transfer.transferType),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        transfer.transferType.displayName.toUpperCase(),
                        style: TextStyle(
                          color: _getTransferTypeColor(transfer.transferType),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, size: 10, color: AppColors.success),
                      SizedBox(width: 4),
                      Text(
                        'Confirmed',
                        style: TextStyle(
                          color: AppColors.success,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Player info
            Row(
              children: [
                PlayerPhoto(url: transfer.playerImageURL, size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transfer.playerName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (transfer.positionAndAge != null)
                        Text(
                          transfer.positionAndAge!,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      if (transfer.marketValue != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.trending_up,
                                size: 11,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Market Value: ${transfer.marketValue}',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: theme.divider, height: 1),
            const SizedBox(height: 12),
            // Club transfer row
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      TeamLogo(url: transfer.fromClubLogoURL, size: 36),
                      const SizedBox(height: 6),
                      Text(
                        transfer.fromClub,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Icon(
                      Icons.arrow_forward,
                      size: 16,
                      color: _getTransferTypeColor(transfer.transferType),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: transfer.hasPaidFee
                            ? AppColors.primary
                            : _getFeeColor(transfer).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        transfer.feeDisplay,
                        style: TextStyle(
                          color: transfer.hasPaidFee
                              ? AppColors.black
                              : _getFeeColor(transfer),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Column(
                    children: [
                      TeamLogo(url: transfer.toClubLogoURL, size: 36),
                      const SizedBox(height: 6),
                      Text(
                        transfer.toClub,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Footer
            Row(
              children: [
                if (transfer.contractDuration != null) ...[
                  const Icon(Icons.calendar_today, size: 10, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    'Contract: ${transfer.contractDuration}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const Spacer(),
                if (transfer.source != null) ...[
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: AppColors.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    transfer.source!,
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (transfer.timeAgo.isNotEmpty) ...[
                  const Text(
                    '•',
                    style: TextStyle(color: AppColors.textTertiary, fontSize: 8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    transfer.timeAgo,
                    style: const TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getTransferTypeColor(TransferType type) {
    switch (type) {
      case TransferType.loan:
      case TransferType.loanReturn:
        return const Color(0xFFFFA726); // Orange for loans
      case TransferType.freeAgent:
        return AppColors.success;
      default:
        return AppColors.primary;
    }
  }

  IconData _getTransferTypeIcon(TransferType type) {
    switch (type) {
      case TransferType.loan:
        return Icons.sync;
      case TransferType.loanReturn:
        return Icons.undo;
      case TransferType.freeAgent:
        return Icons.person_add;
      case TransferType.transfer:
        return Icons.swap_horiz;
      case TransferType.contract:
        return Icons.edit;
    }
  }

  Color _getFeeColor(Transfer transfer) {
    if (transfer.isLoan) {
      return const Color(0xFFFFA726); // Orange for loans
    }
    return AppColors.success; // Green for free
  }
}

// Transfer Highlight Card (horizontal carousel)
class _TransferHighlightCard extends StatelessWidget {
  final Transfer transfer;

  const _TransferHighlightCard({required this.transfer});

  Color get typeColor {
    switch (transfer.transferType) {
      case TransferType.loan:
      case TransferType.loanReturn:
        return const Color(0xFFFFA726);
      case TransferType.freeAgent:
        return AppColors.success;
      default:
        return AppColors.primary;
    }
  }

  String _shortName(String fullName) {
    final parts = fullName.split(' ');
    if (parts.length >= 2) {
      final firstInitial = parts.first.isNotEmpty ? parts.first[0] : '';
      final lastName = parts.last;
      return '$firstInitial. $lastName';
    }
    return fullName;
  }

  String get _playerInitials {
    final parts = transfer.playerName.split(' ');
    if (parts.length >= 2) {
      final first = parts.first.isNotEmpty ? parts.first[0] : '';
      final last = parts.last.isNotEmpty ? parts.last[0] : '';
      return '$first$last';
    }
    return transfer.playerName.substring(0, transfer.playerName.length.clamp(0, 2)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    return GlassBackground(
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: 130,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Type badge at top
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: typeColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      transfer.transferType.displayName.toUpperCase(),
                      style: TextStyle(
                        color: typeColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Player photo
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: typeColor.withValues(alpha: 0.5), width: 2),
                ),
                child: ClipOval(
                  child: transfer.playerImageURL != null
                      ? CachedImage(
                          url: transfer.playerImageURL,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          color: theme.surfaceLight,
                          child: Center(
                            child: Text(
                              _playerInitials,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            // Player name
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 8, right: 8),
              child: Text(
                _shortName(transfer.playerName),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            // Position
            if (transfer.position != null)
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  transfer.position!,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ),
            // Club logos
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TeamLogo(url: transfer.fromClubLogoURL, size: 24),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right, size: 10, color: typeColor),
                  const SizedBox(width: 6),
                  TeamLogo(url: transfer.toClubLogoURL, size: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Transfer News Card
class _TransferNewsCard extends StatelessWidget {
  final TransferNews news;

  const _TransferNewsCard({required this.news});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _showDetail(context),
        child: GlassBackground(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                news.title,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 10),
              Text(
                news.description,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF00A651), // TransferMarkt green
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'transfermarkt.com',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (news.timeAgo.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    const Text(
                      '·',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      news.timeAgo,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const Spacer(),
                  const Icon(
                    Icons.arrow_outward,
                    size: 12,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _TransferNewsDetailSheet(news: news),
    );
  }
}

// Transfer News Detail Sheet
class _TransferNewsDetailSheet extends StatelessWidget {
  final TransferNews news;

  const _TransferNewsDetailSheet({required this.news});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: theme.gradientTop,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textSecondary.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.close, color: AppColors.textPrimary),
                  ),
                  const Spacer(),
                  const Text(
                    'Transfer News',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _openInBrowser(),
                    child: const Icon(Icons.open_in_new, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            Divider(color: theme.divider, height: 1),
            // Content
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      news.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00A651),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'transfermarkt.com',
                          style: TextStyle(
                            color: Color(0xFF00A651),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          news.timeAgo,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      news.description,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 15,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _openInBrowser,
                        icon: const Icon(Icons.open_in_browser),
                        label: Text(Localizer.instance.t('news.read_full_article')),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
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
    );
  }

  void _openInBrowser() async {
    final uri = Uri.tryParse(news.link);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

