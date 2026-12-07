import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// All Matches — mirrors the website's /all-matches page: a list of
/// matches with league, year and season filters. Each row shows
/// home vs away, the score and the date; tap opens the match.
///
/// Endpoints (verified against ChampionFootballer-server):
///   GET /matches?leagueId=&seasonId=&all=1  -> { matches: [{
///     id, leagueId, seasonId, date, status, homeTeamName,
///     awayTeamName, homeTeamGoals, awayTeamGoals, league }] }
///   GET /leagues                            -> league filter options
///   GET /leagues/{id}/seasons              -> season filter options
class AllMatchesScreen extends StatefulWidget {
  const AllMatchesScreen({super.key});

  @override
  State<AllMatchesScreen> createState() => _AllMatchesScreenState();
}

class _AllMatchesScreenState extends State<AllMatchesScreen> {
  List<League> _leagues = [];
  List<Map<String, dynamic>> _matches = [];
  List<Map<String, dynamic>> _seasons = [];
  String _leagueId = '';
  String _seasonId = '';
  String _year = '';
  bool _loading = true;
  bool _loadingSeasons = false;
  String? _error;

  List<String> get _years {
    final years = <String>{};
    for (final m in _matches) {
      final d = DateTime.tryParse((m['date'] ?? '').toString());
      if (d != null) years.add('${d.year}');
    }
    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return sorted;
  }

  List<Map<String, dynamic>> get _filtered {
    return _matches.where((m) {
      if (_year.isEmpty) return true;
      final d = DateTime.tryParse((m['date'] ?? '').toString());
      return d != null && '${d.year}' == _year;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final results = await Future.wait([
        api.get('/leagues').catchError((_) => null),
        api.get('/matches', query: {
          'all': '1',
          if (_leagueId.isNotEmpty) 'leagueId': _leagueId,
          if (_seasonId.isNotEmpty) 'seasonId': _seasonId,
        }),
      ]);
      final leagues = _parseLeagues(results[0]);
      final matches = _asMaps(results[1] is Map<String, dynamic>
          ? (results[1] as Map<String, dynamic>)['matches']
          : results[1]);
      if (!mounted) return;
      setState(() {
        _leagues = leagues;
        _matches = matches;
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

  Future<void> _loadSeasons(String leagueId) async {
    if (leagueId.isEmpty) {
      setState(() => _seasons = []);
      return;
    }
    setState(() => _loadingSeasons = true);
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/leagues/$leagueId/seasons');
      final seasons = data is Map<String, dynamic>
          ? _asMaps(data['seasons'])
          : _asMaps(data);
      if (!mounted) return;
      setState(() {
        _seasons = seasons;
        _loadingSeasons = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingSeasons = false);
    }
  }

  List<League> _parseLeagues(dynamic data) {
    if (data is List) {
      return data
          .map((e) => League.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    if (data is Map<String, dynamic>) {
      final list = data['leagues'] ?? data['data'];
      if (list is List) {
        return list
            .map((e) =>
                League.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    }
    return const [];
  }

  static List<Map<String, dynamic>> _asMaps(dynamic v) {
    if (v is List) {
      return v
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  String _formatDate(String raw) {
    if (raw.isEmpty) return '';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return DateFormat('d MMM yyyy').format(d);
  }

  void _onLeagueChanged(String? value) {
    setState(() {
      _leagueId = value ?? '';
      _seasonId = '';
      _year = '';
    });
    _loadSeasons(_leagueId);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('ALL MATCHES', style: AppText.pageTitle),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _leagueId,
                    decoration:
                        const InputDecoration(labelText: 'League'),
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('All Leagues')),
                      ..._leagues.map((l) => DropdownMenuItem(
                          value: l.id, child: Text(l.name))),
                    ],
                    onChanged: _onLeagueChanged,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _seasonId,
                    decoration: const InputDecoration(labelText: 'Season'),
                    items: [
                      const DropdownMenuItem(
                          value: '', child: Text('All Seasons')),
                      ..._seasons.map((s) {
                        final id = (s['id'] ?? s['_id'] ?? '').toString();
                        final label = (s['name'] ??
                                (s['seasonNumber'] != null
                                    ? 'Season ${s['seasonNumber']}'
                                    : 'Season'))
                            .toString();
                        return DropdownMenuItem(
                            value: id, child: Text(label));
                      }),
                    ],
                    onChanged: _loadingSeasons
                        ? null
                        : (v) {
                            setState(() => _seasonId = v ?? '');
                            _load();
                          },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: DropdownButtonFormField<String>(
              value: _year,
              decoration: const InputDecoration(labelText: 'Year'),
              items: [
                const DropdownMenuItem(value: '', child: Text('All Years')),
                ..._years.map((y) =>
                    DropdownMenuItem(value: y, child: Text(y))),
              ],
              onChanged: (v) => setState(() => _year = v ?? ''),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: LoadingView(message: 'Loading matches...'),
            )
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else if (_filtered.isEmpty)
            const EmptyView(
                message: 'No matches found for these filters',
                icon: Icons.sports_soccer_outlined)
          else
            ..._filtered.map(_matchTile),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _matchTile(Map<String, dynamic> m) {
    final id = (m['id'] ?? m['_id'] ?? '').toString();
    final home = (m['homeTeamName'] ?? m['home'] ?? 'Home').toString();
    final away = (m['awayTeamName'] ?? m['away'] ?? 'Away').toString();
    final homeGoals = m['homeTeamGoals'];
    final awayGoals = m['awayTeamGoals'];
    final hasScore = homeGoals != null && awayGoals != null;
    final status = (m['status'] ?? '').toString();
    final isResult = status.toUpperCase().contains('RESULT') ||
        status.toUpperCase().contains('PUBLISHED') ||
        hasScore;
    final leagueName = m['league'] is Map
        ? ((m['league'] as Map)['name'] ?? '').toString()
        : (m['leagueName'] ?? '').toString();
    return CfCard(
      onTap: id.isEmpty
          ? null
          : () => Navigator.pushNamed(context, Routes.matchDetail,
              arguments: id),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$home  vs  $away', style: AppText.cardTitle),
                const SizedBox(height: 2),
                Text(
                  [
                    _formatDate((m['date'] ?? '').toString()),
                    if (leagueName.isNotEmpty) leagueName,
                    if (status.isNotEmpty) status,
                  ].where((s) => s.isNotEmpty).join('  •  '),
                  style: AppText.smallDim,
                ),
              ],
            ),
          ),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isResult ? AppColors.primary : AppColors.surface2,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              hasScore ? '$homeGoals - $awayGoals' : 'vs',
              style: const TextStyle(
                  fontWeight: FontWeight.w800, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}
