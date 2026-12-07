import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'player_api.dart';

/// Player profile — mirrors the website's /player/[id] page
/// (src/app/player/[id]/_components/page.tsx + PlayerProfileHeader,
/// PlayerStatsRow, HistoryCard, TrophiesCard).
///
/// Data: GET /players/{id}/profile (player + leagues + match timeline),
/// GET /players/{id}/history-records and GET /players/{id}/trophies.
/// Stats are summed from the match timeline, exactly like the website.
class PlayerProfileScreen extends StatefulWidget {
  const PlayerProfileScreen({super.key, required this.playerId});

  final String playerId;

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  PlayerProfileData? _data;
  HistoryRecords? _history;
  TrophiesData? _trophies;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  List<LeagueRef> _leagues = const [];
  List<int> _years = const [];
  String _leagueFilter = 'all';
  String _yearFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadBase();
  }

  Future<void> _loadBase() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final results = await Future.wait([
        fetchPlayerProfile(api, widget.playerId),
        fetchHistoryRecords(api, widget.playerId).catchError((_) => null),
        fetchTrophies(api, widget.playerId).catchError((_) => null),
      ]);
      if (!mounted) return;
      final profile = results[0] as PlayerProfileData;
      setState(() {
        _data = profile;
        _history = results[1] as HistoryRecords?;
        _trophies = results[2] as TrophiesData?;
        _leagues = profile.leagues;
        _years = profile.years;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _applyFilter() async {
    setState(() => _refreshing = true);
    final api = context.read<ApiClient>();
    try {
      final profile = await fetchPlayerProfile(
        api,
        widget.playerId,
        leagueId: _leagueFilter,
        year: _yearFilter,
      );
      if (!mounted) return;
      setState(() {
        _data = profile;
        _refreshing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _refreshing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not apply filter')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PLAYER PROFILE')),
      body: _loading
          ? const LoadingView(message: 'Loading player...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _loadBase)
              : _data == null
                  ? const EmptyView(message: 'Player not found')
                  : RefreshIndicator(
                      onRefresh: _loadBase,
                      color: AppColors.primary,
                      child: _buildBody(),
                    ),
    );
  }

  Widget _buildBody() {
    final data = _data!;
    final tier = XpTier.of(data.xp);
    final tierColor = _hexColor(tier.cardColor);
    final progress = tier.maxXp > tier.minXp
        ? ((data.xp - tier.minXp) / (tier.maxXp - tier.minXp))
            .clamp(0.0, 1.0)
        : 1.0;
    return ListView(
      children: [
        if (_refreshing)
          const LinearProgressIndicator(color: AppColors.primary),
        // ---- Header (web: PlayerProfileHeader) ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Avatar(
                name: data.name,
                imageUrl: data.avatarUrl,
                radius: 46,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.name.toUpperCase(),
                      style: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (data.position.isNotEmpty ||
                        data.positionType.isNotEmpty)
                      Text(
                        (data.position.isNotEmpty
                                ? data.position
                                : data.positionType)
                            .toUpperCase(),
                        style: const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.text,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        XpStar(
                          size: 28,
                          color: _hexColor(tier.starColor),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tier.title,
                          style: TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: tierColor,
                          ),
                        ),
                      ],
                    ),
                    if (data.shirtNo.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Shirt No. ${data.shirtNo}',
                          style: AppText.smallDim),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        // ---- XP box + tier chip + progress (web header right side) ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  border: Border.all(color: AppColors.text),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  data.xp.toString(),
                  style: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: tierColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    tier.title.toUpperCase(),
                    style: const TextStyle(
                      fontFamily: AppTheme.fontFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.surface2,
              valueColor: AlwaysStoppedAnimation<Color>(tierColor),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            tier.maxXp >= (1 << 60)
                ? '${data.xp} XP — top tier reached'
                : '${data.xp} / ${tier.maxXp} XP to ${tier.title}',
            style: AppText.smallDim,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pushNamed(
                context,
                Routes.playerCareer,
                arguments: widget.playerId,
              ),
              icon: const Icon(Icons.bar_chart, size: 18),
              label: const Text('VIEW CAREER'),
            ),
          ),
        ),
        // ---- Filters (web: league / year dropdowns) ----
        if (_leagues.isNotEmpty || _years.isNotEmpty) ...[
          const SizedBox(height: 8),
          _filterRow(
            label: 'League',
            values: _leagues.map((l) => l.id).toList(),
            labels: _leagues.map((l) => l.name).toList(),
            selected: _leagueFilter,
            onSelected: (v) {
              setState(() => _leagueFilter = v);
              _applyFilter();
            },
          ),
          _filterRow(
            label: 'Year',
            values: _years.map((y) => y.toString()).toList(),
            labels: _years.map((y) => y.toString()).toList(),
            selected: _yearFilter,
            onSelected: (v) {
              setState(() => _yearFilter = v);
              _applyFilter();
            },
          ),
        ],
        // ---- Stats grid (web: PlayerStatsRow, mobile layout) ----
        const SectionHeader(title: 'Stats'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.6,
            children: [
              _StatTile(label: 'APPS', value: '${data.appearances}'),
              _StatTile(label: 'GOALS', value: '${data.goals}'),
              _StatTile(label: 'ASSISTS', value: '${data.assists}'),
              _StatTile(
                  label: 'CLEAN SHEET', value: '${data.cleanSheets}'),
              _StatTile(
                  label: 'MOTM VOTES', value: '${data.motmVotes}'),
              _StatTile(
                  label: 'DEFENSIVE IMP.',
                  value: '${data.defensiveVotes}'),
              _StatTile(
                  label: '+ MENTALITY',
                  value: '${data.mentalityVotes}'),
              _StatTile(
                label: 'TOTAL XP',
                value: '${data.xp} xp',
                highlight: true,
              ),
            ],
          ),
        ),
        // ---- W / D / L ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              _ResultChip(
                  label: 'W', count: data.wins, color: AppColors.success),
              const SizedBox(width: 8),
              _ResultChip(
                  label: 'D', count: data.draws, color: AppColors.textDim),
              const SizedBox(width: 8),
              _ResultChip(
                  label: 'L', count: data.losses, color: AppColors.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${data.appearances} matches played',
                  style: AppText.smallDim,
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        // ---- Leagues ----
        if (_leagues.isNotEmpty) ...[
          const SectionHeader(title: 'Leagues'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _leagues
                  .map((l) => ActionChip(
                        label: Text(l.name),
                        backgroundColor: AppColors.surface2,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          color: AppColors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                        onPressed: () => Navigator.pushNamed(
                          context,
                          Routes.leagueDetail,
                          arguments: l.id,
                        ),
                      ))
                  .toList(),
            ),
          ),
        ],
        // ---- History & Records (web: HistoryCard) ----
        const SectionHeader(title: 'History & Records'),
        CfCard(
          child: _history == null
              ? const Text(
                  'History records could not be loaded.',
                  style: AppText.dim,
                )
              : Column(
                  children: [
                    _HistoryRow(
                        label: 'Longest Win Streak',
                        value: '${_history!.longestWinStreak}'),
                    _HistoryRow(
                        label: 'Most Goals Scored In A League',
                        value: '${_history!.mostGoalsInLeague}'),
                    _HistoryRow(
                        label: 'Most MOTM Votes Received In A League',
                        value: '${_history!.mostMotmInLeague}'),
                    _HistoryRow(
                        label: 'Largest Win Margin',
                        value: _history!.longestWinMargin.isEmpty
                            ? '—'
                            : _history!.longestWinMargin),
                    _HistoryRow(
                        label: 'Highest XP In A League',
                        value: '${_history!.highestXpInLeague}'),
                  ],
                ),
        ),
        // ---- Trophies (web: TrophiesCard) ----
        const SectionHeader(title: 'Trophies'),
        CfCard(
          child: _trophies == null
              ? const Text(
                  'Trophies could not be loaded.',
                  style: AppText.dim,
                )
              : _trophies!.total == 0
                  ? const Text('No trophies yet.', style: AppText.dim)
                  : Column(
                      children: _trophies!.counts.entries
                          .map((e) => _HistoryRow(
                                label: _prettifyTrophy(e.key),
                                value: 'x${e.value}',
                              ))
                          .toList(),
                    ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _filterRow({
    required String label,
    required List<String> values,
    required List<String> labels,
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    final chips = <Widget>[
      ChoiceChip(
        label: Text('All $label'),
        selected: selected == 'all',
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface2,
        labelStyle: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color: selected == 'all' ? Colors.white : AppColors.textDim,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        onSelected: (_) => onSelected('all'),
      ),
    ];
    for (var i = 0; i < values.length; i++) {
      chips.add(ChoiceChip(
        label: Text(labels[i]),
        selected: selected == values[i],
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface2,
        labelStyle: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color: selected == values[i] ? Colors.white : AppColors.textDim,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        onSelected: (_) => onSelected(values[i]),
      ));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(label, style: AppText.smallDim),
            ),
            ...chips
                .map((c) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: c,
                    )),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: AppText.smallDim),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color:
                  highlight ? AppColors.success : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultChip extends StatelessWidget {
  const _ResultChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label  $count',
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontWeight: FontWeight.w800,
          fontSize: 13,
          color: color,
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: AppText.dim),
          ),
          Text(
            value,
            style: const TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

Color _hexColor(String hex, [Color fallback = AppColors.primary]) {
  var h = hex.replaceAll('#', '').trim();
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return fallback;
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(v);
}

String _prettifyTrophy(String key) {
  final words = key
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
  return words.isEmpty ? key : words;
}
