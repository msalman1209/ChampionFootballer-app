import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'player_api.dart';

/// Player career — PERFORMANCE tab. Mirrors the website's
/// /player/[id]/career page (src/app/player/[id]/career/page.tsx).
///
/// The chart groups matches by date (Daily) or month (Monthly). Every bar
/// is the total **Match XP only** for that date — the website deliberately
/// excludes achievement XP from the chart (see the 444-XP fix). The line
/// chart below it is the running cumulative Match XP total.
///
/// Data: GET /players/{id}/profile (match timeline with
/// playerStats.xpAwarded) for the chart, plus
/// GET /players/{id}/career-dashboard?leagueId=&year=&seasonId= for the
/// summary strip. League/year filters are sent to the API; the season
/// filter is applied to the fetched matches on the client, like the web.
class PlayerCareerScreen extends StatefulWidget {
  const PlayerCareerScreen({super.key, required this.playerId});

  final String playerId;

  @override
  State<PlayerCareerScreen> createState() => _PlayerCareerScreenState();
}

class _ChartPoint {
  _ChartPoint({
    required this.key,
    required this.label,
    required this.matchXp,
    required this.matches,
    required this.cumulative,
  });

  final String key;
  final String label;
  final int matchXp;
  final int matches;
  final int cumulative;
}

class _SeasonOption {
  _SeasonOption({required this.id, required this.label});

  final String id;
  final String label;
}

class _PlayerCareerScreenState extends State<PlayerCareerScreen> {
  PlayerProfileData? _base;
  CareerDashboardData? _dashboard;
  List<ProfileMatch> _matches = const [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  List<LeagueRef> _leagues = const [];
  List<int> _years = const [];
  List<_SeasonOption> _seasons = const [];
  String _leagueFilter = 'all';
  String _yearFilter = 'all';
  String _seasonFilter = 'all';
  String _groupMode = 'daily'; // 'daily' | 'monthly'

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
        fetchCareerDashboard(api, widget.playerId)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      final profile = results[0] as PlayerProfileData;
      setState(() {
        _base = profile;
        _dashboard = results[1] as CareerDashboardData?;
        _matches = profile.matches;
        _leagues = profile.leagues;
        _years = profile.years;
        _seasons = _deriveSeasons(profile.matches);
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

  /// Seasons are derived from the match timeline in chronological order,
  /// like the website's season fallback (season numbers from chronology).
  List<_SeasonOption> _deriveSeasons(List<ProfileMatch> matches) {
    final seen = <String>[];
    for (final m in matches) {
      if (m.seasonId.isNotEmpty && !seen.contains(m.seasonId)) {
        seen.add(m.seasonId);
      }
    }
    return [
      for (var i = 0; i < seen.length; i++)
        _SeasonOption(id: seen[i], label: 'Season ${i + 1}'),
    ];
  }

  List<ProfileMatch> get _seasonFiltered {
    if (_seasonFilter == 'all') return _matches;
    return _matches.where((m) => m.seasonId == _seasonFilter).toList();
  }

  Future<void> _applyLeagueYear() async {
    setState(() => _refreshing = true);
    final api = context.read<ApiClient>();
    try {
      final results = await Future.wait([
        fetchPlayerProfile(
          api,
          widget.playerId,
          leagueId: _leagueFilter,
          year: _yearFilter,
        ),
        fetchCareerDashboard(
          api,
          widget.playerId,
          leagueId: _leagueFilter,
          year: _yearFilter,
          seasonId: _seasonFilter,
        ).catchError((_) => null),
      ]);
      if (!mounted) return;
      final profile = results[0] as PlayerProfileData;
      setState(() {
        _matches = profile.matches;
        _dashboard = results[1] as CareerDashboardData?;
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

  Future<void> _applySeason() async {
    // Matches are filtered on the client; only the dashboard summary
    // is re-fetched for the selected season.
    setState(() => _refreshing = true);
    final api = context.read<ApiClient>();
    try {
      final dashboard = await fetchCareerDashboard(
        api,
        widget.playerId,
        leagueId: _leagueFilter,
        year: _yearFilter,
        seasonId: _seasonFilter,
      ).catchError((_) => null);
      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _refreshing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _refreshing = false);
    }
  }

  /// Group matches into chart points. Only matches with Match XP > 0 are
  /// plotted, like the website (`calcMatchPoints(m.playerStats) > 0`).
  List<_ChartPoint> get _points {
    final scored = _seasonFiltered.where((m) =>
        m.xpAwarded > 0 && m.dateTime != null);
    final totals = <String, int>{};
    final counts = <String, int>{};
    final labels = <String, String>{};
    for (final m in scored) {
      final d = m.dateTime!;
      final key = _groupMode == 'monthly'
          ? DateFormat('yyyy-MM').format(d)
          : DateFormat('yyyy-MM-dd').format(d);
      totals[key] = (totals[key] ?? 0) + m.xpAwarded;
      counts[key] = (counts[key] ?? 0) + 1;
      labels[key] = _groupMode == 'monthly'
          ? DateFormat('MMM').format(d)
          : DateFormat('d MMM').format(d);
    }
    final keys = totals.keys.toList()..sort();
    var cumulative = 0;
    final points = <_ChartPoint>[];
    for (final k in keys) {
      cumulative += totals[k]!;
      points.add(_ChartPoint(
        key: k,
        label: labels[k] ?? k,
        matchXp: totals[k]!,
        matches: counts[k]!,
        cumulative: cumulative,
      ));
    }
    return points;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PERFORMANCE')),
      body: _loading
          ? const LoadingView(message: 'Loading career...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _loadBase)
              : _base == null
                  ? const EmptyView(
                      message: 'No career data found',
                      icon: Icons.bar_chart_outlined,
                    )
                  : RefreshIndicator(
                      onRefresh: _loadBase,
                      color: AppColors.primary,
                      child: _buildBody(),
                    ),
    );
  }

  Widget _buildBody() {
    final base = _base!;
    final points = _points;
    final totalXp = _seasonFiltered.fold<int>(
        0, (s, m) => s + m.xpAwarded);
    final matchesPlayed = _seasonFiltered.length;
    final avgXp = matchesPlayed > 0
        ? (totalXp / matchesPlayed).toStringAsFixed(1)
        : '0';
    return ListView(
      children: [
        if (_refreshing)
          const LinearProgressIndicator(color: AppColors.primary),
        // ---- Player + summary strip ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Avatar(
                  name: base.name,
                  imageUrl: base.avatarUrl,
                  radius: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      base.name.toUpperCase(),
                      style: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppColors.text,
                      ),
                    ),
                    Text(
                      '${base.xp} XP total',
                      style: AppText.smallDim,
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  Routes.playerDetail,
                  arguments: widget.playerId,
                ),
                child: const Text('PROFILE'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(
            children: [
              _SummaryTile(
                label: 'MATCHES',
                value: '${_dashboard?.played ?? matchesPlayed}',
              ),
              const SizedBox(width: 8),
              _SummaryTile(
                label: 'WINS',
                value: '${_dashboard?.wins ?? base.wins}',
              ),
              const SizedBox(width: 8),
              _SummaryTile(
                label: 'GOALS',
                value: '${_dashboard?.goals ?? base.goals}',
              ),
              const SizedBox(width: 8),
              _SummaryTile(label: 'AVG XP', value: avgXp),
            ],
          ),
        ),
        // ---- Filters ----
        const SizedBox(height: 12),
        _filterRow(
          label: 'League',
          values: _leagues.map((l) => l.id).toList(),
          labels: _leagues.map((l) => l.name).toList(),
          selected: _leagueFilter,
          onSelected: (v) {
            setState(() {
              _leagueFilter = v;
              _seasonFilter = 'all';
            });
            _applyLeagueYear();
          },
        ),
        _filterRow(
          label: 'Year',
          values: _years.map((y) => y.toString()).toList(),
          labels: _years.map((y) => y.toString()).toList(),
          selected: _yearFilter,
          onSelected: (v) {
            setState(() => _yearFilter = v);
            _applyLeagueYear();
          },
        ),
        if (_seasons.isNotEmpty)
          _filterRow(
            label: 'Season',
            values: _seasons.map((s) => s.id).toList(),
            labels: _seasons.map((s) => s.label).toList(),
            selected: _seasonFilter,
            onSelected: (v) {
              setState(() => _seasonFilter = v);
              _applySeason();
            },
          ),
        // ---- Grouping toggle (web: weekly / monthly) ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment<String>(
                value: 'daily',
                label: Text('DAILY'),
                icon: Icon(Icons.calendar_view_day, size: 16),
              ),
              ButtonSegment<String>(
                value: 'monthly',
                label: Text('MONTHLY'),
                icon: Icon(Icons.calendar_view_month, size: 16),
              ),
            ],
            selected: {_groupMode},
            onSelectionChanged: (s) =>
                setState(() => _groupMode = s.first),
            style: ButtonStyle(
              backgroundColor:
                  WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return AppColors.primary;
                }
                return AppColors.surface2;
              }),
              foregroundColor:
                  WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return Colors.white;
                }
                return AppColors.textDim;
              }),
              side: WidgetStateProperty.all(
                const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ),
        // ---- XP bar chart ----
        const SectionHeader(title: 'Total XP Points'),
        if (points.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: EmptyView(
              message: 'No matches with XP yet for this selection.',
              icon: Icons.bar_chart_outlined,
            ),
          )
        else ...[
          _BarChart(points: points),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Each bar is one ${_groupMode == 'daily' ? 'date' : 'month'} total — Match XP only. '
              'Achievement XP is not included in this chart.',
              style: AppText.smallDim,
            ),
          ),
          const SectionHeader(title: 'Cumulative XP'),
          _CumulativeChart(points: points),
        ],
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
      _FilterChip(
        label: 'All',
        selected: selected == 'all',
        onTap: () => onSelected('all'),
      ),
    ];
    for (var i = 0; i < values.length; i++) {
      chips.add(_FilterChip(
        label: labels[i],
        selected: selected == values[i],
        onTap: () => onSelected(values[i]),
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface2,
      labelStyle: TextStyle(
        fontFamily: AppTheme.fontFamily,
        color: selected ? Colors.white : AppColors.textDim,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: AppText.smallDim),
          ],
        ),
      ),
    );
  }
}

/// Match-XP bar chart. Tapping a bar shows a tooltip with the date,
/// matches on that date, Match XP and the running cumulative total —
/// the same tooltip content as the website.
class _BarChart extends StatelessWidget {
  const _BarChart({required this.points});

  final List<_ChartPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxXp = points.fold<int>(0, (m, p) => p.matchXp > m ? p.matchXp : m);
    final maxY =
        (maxXp * 1.15).ceilToDouble().clamp(10.0, double.infinity).toDouble();
    final screenWidth = MediaQuery.of(context).size.width;
    final chartWidth = (points.length * 46.0 + 48)
        .clamp(screenWidth - 32, double.infinity)
        .toDouble();
    final labelInterval = (points.length / 6).ceil().clamp(1, 99);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: chartWidth,
            height: 240,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                barGroups: [
                  for (var i = 0; i < points.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: points[i].matchXp.toDouble(),
                          color: AppColors.primary,
                          width: 20,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: (maxY / 4).ceilToDouble(),
                  getDrawingHorizontalLine: (value) => const FlLine(
                    color: AppColors.border,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: (maxY / 4).ceilToDouble(),
                      getTitlesWidget: (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          value.toInt().toString(),
                          style: AppText.smallDim,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: labelInterval.toDouble(),
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            points[i].label,
                            style: AppText.smallDim,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surface3,
                    tooltipPadding: const EdgeInsets.all(10),
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final p = points[group.x.toInt()];
                      return BarTooltipItem(
                        '',
                        const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          color: AppColors.text,
                          fontSize: 12,
                        ),
                        children: [
                          TextSpan(
                            text: '${p.label}\n',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          TextSpan(
                            text:
                                '${p.matches} match${p.matches == 1 ? '' : 'es'}\n',
                            style: const TextStyle(
                                color: AppColors.textDim),
                          ),
                          TextSpan(
                            text: 'Match XP: ${p.matchXp}\n',
                            style: const TextStyle(
                                color: AppColors.text),
                          ),
                          TextSpan(
                            text: 'Cumulative: ${p.cumulative}',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Running cumulative Match XP line chart.
class _CumulativeChart extends StatelessWidget {
  const _CumulativeChart({required this.points});

  final List<_ChartPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxCum =
        points.fold<int>(0, (m, p) => p.cumulative > m ? p.cumulative : m);
    final maxY =
        (maxCum * 1.1).ceilToDouble().clamp(10.0, double.infinity).toDouble();
    final screenWidth = MediaQuery.of(context).size.width;
    final chartWidth = (points.length * 46.0 + 48)
        .clamp(screenWidth - 32, double.infinity)
        .toDouble();
    final labelInterval = (points.length / 6).ceil().clamp(1, 99);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: chartWidth,
            height: 180,
            child: LineChart(
              LineChartData(
                maxY: maxY,
                minY: 0,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: (maxY / 4).ceilToDouble(),
                  getDrawingHorizontalLine: (value) => const FlLine(
                    color: AppColors.border,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: (maxY / 4).ceilToDouble(),
                      getTitlesWidget: (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          value.toInt().toString(),
                          style: AppText.smallDim,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: labelInterval.toDouble(),
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            points[i].label,
                            style: AppText.smallDim,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surface3,
                    tooltipPadding: const EdgeInsets.all(10),
                    getTooltipItems: (spots) => spots
                        .map((s) => LineTooltipItem(
                              '${points[s.x.toInt()].label}\n'
                              'Cumulative: ${points[s.x.toInt()].cumulative}',
                              const TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                color: AppColors.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ))
                        .toList(),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < points.length; i++)
                        FlSpot(
                            i.toDouble(), points[i].cumulative.toDouble()),
                    ],
                    isCurved: false,
                    color: AppColors.gold,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.gold.withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
