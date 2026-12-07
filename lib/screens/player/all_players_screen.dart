import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'player_api.dart';

/// All Players — mirrors the website's /all-players page
/// (src/app/all-players/_components/page.tsx).
///
/// Data: GET /leagues/user-leagues for the filter lists, then
/// GET /players/by-league?leagueId=&seasonId= per league (in parallel
/// when "All" is selected, like the website). Players are de-duplicated
/// by id and sorted by XP. Search filters by name on the client.
class AllPlayersScreen extends StatefulWidget {
  const AllPlayersScreen({super.key});

  @override
  State<AllPlayersScreen> createState() => _AllPlayersScreenState();
}

class _AllPlayersScreenState extends State<AllPlayersScreen> {
  List<UserLeagueInfo> _leagues = const [];
  List<User> _players = const [];
  bool _loading = true;
  bool _loadingPlayers = false;
  String? _error;

  String _query = '';
  String _leagueFilter = 'all';
  String _yearFilter = 'all';
  String _seasonFilter = 'all';

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<int> get _years {
    final years = <int>{};
    for (final info in _leagues) {
      final created = DateTime.tryParse(info.league.createdAt);
      if (created != null) years.add(created.year);
    }
    return years.toList()..sort((a, b) => b.compareTo(a));
  }

  List<UserLeagueInfo> get _yearFilteredLeagues {
    if (_yearFilter == 'all') return _leagues;
    final year = int.tryParse(_yearFilter);
    return _leagues.where((info) {
      final created = DateTime.tryParse(info.league.createdAt);
      return created != null && created.year == year;
    }).toList();
  }

  List<LeagueSeason> get _seasonsForSelectedLeague {
    if (_leagueFilter == 'all') return const [];
    final info = _leagues
        .where((l) => l.league.id == _leagueFilter)
        .toList();
    return info.isEmpty ? const [] : info.first.seasons;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final leagues = await fetchUserLeagues(api);
      if (!mounted) return;
      setState(() {
        _leagues = leagues;
        _loading = false;
      });
      await _loadPlayers();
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

  Future<void> _loadPlayers() async {
    setState(() => _loadingPlayers = true);
    final api = context.read<ApiClient>();
    try {
      final targets = _leagueFilter == 'all'
          ? _yearFilteredLeagues
          : _yearFilteredLeagues
              .where((l) => l.league.id == _leagueFilter)
              .toList();
      final results = await Future.wait(
        targets.map((info) => fetchPlayersByLeague(
              api,
              info.league.id,
              seasonId:
                  _leagueFilter == 'all' ? null : _seasonFilter,
            ).catchError((_) => <User>[])),
      );
      final byId = <String, User>{};
      for (final list in results) {
        for (final user in list) {
          byId[user.id] = user;
        }
      }
      final players = byId.values.toList()
        ..sort((a, b) => b.xp.compareTo(a.xp));
      if (!mounted) return;
      setState(() {
        _players = players;
        _loadingPlayers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingPlayers = false);
    }
  }

  List<User> get _visiblePlayers {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _players;
    return _players
        .where((p) =>
            p.fullName.toLowerCase().contains(q) ||
            p.email.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ALL PLAYERS')),
      body: _loading
          ? const LoadingView(message: 'Loading players...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    // ---- Search ----
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Search players by name...',
                          prefixIcon: const Icon(Icons.search,
                              color: AppColors.textMuted),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear,
                                      color: AppColors.textMuted),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                      ),
                    ),
                    // ---- League filter ----
                    _filterRow(
                      label: 'League',
                      values:
                          _leagues.map((l) => l.league.id).toList(),
                      labels:
                          _leagues.map((l) => l.league.name).toList(),
                      selected: _leagueFilter,
                      onSelected: (v) {
                        setState(() {
                          _leagueFilter = v;
                          _seasonFilter = 'all';
                        });
                        _loadPlayers();
                      },
                    ),
                    // ---- Year filter ----
                    if (_years.isNotEmpty)
                      _filterRow(
                        label: 'Year',
                        values:
                            _years.map((y) => y.toString()).toList(),
                        labels:
                            _years.map((y) => y.toString()).toList(),
                        selected: _yearFilter,
                        onSelected: (v) {
                          setState(() {
                            _yearFilter = v;
                            // Auto-adjust like the website: if the
                            // selected league has no season in this year,
                            // fall back to All.
                            if (_leagueFilter != 'all' &&
                                !_yearFilteredLeagues.any((l) =>
                                    l.league.id == _leagueFilter)) {
                              _leagueFilter = 'all';
                              _seasonFilter = 'all';
                            }
                          });
                          _loadPlayers();
                        },
                      ),
                    // ---- Season filter (only for a chosen league) ----
                    if (_seasonsForSelectedLeague.isNotEmpty)
                      _filterRow(
                        label: 'Season',
                        values: _seasonsForSelectedLeague
                            .map((s) => s.id)
                            .toList(),
                        labels: _seasonsForSelectedLeague
                            .map((s) => s.label)
                            .toList(),
                        selected: _seasonFilter,
                        onSelected: (v) {
                          setState(() => _seasonFilter = v);
                          _loadPlayers();
                        },
                      ),
                    if (_loadingPlayers)
                      const LinearProgressIndicator(
                          color: AppColors.primary),
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(16, 10, 16, 2),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_visiblePlayers.length} player${_visiblePlayers.length == 1 ? '' : 's'}',
                          style: AppText.smallDim,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _visiblePlayers.isEmpty
                          ? EmptyView(
                              message: _players.isEmpty
                                  ? 'No players found in your leagues yet.'
                                  : 'No players match "$_query".',
                              icon: Icons.people_outlined,
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              color: AppColors.primary,
                              child: ListView.builder(
                                itemCount: _visiblePlayers.length,
                                itemBuilder: (context, index) =>
                                    _playerTile(_visiblePlayers[index]),
                              ),
                            ),
                    ),
                  ],
                ),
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
        label: const Text('All'),
        selected: selected == 'all',
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface2,
        labelStyle: TextStyle(
          fontFamily: AppTheme.fontFamily,
          color:
              selected == 'all' ? Colors.white : AppColors.textDim,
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
          color: selected == values[i]
              ? Colors.white
              : AppColors.textDim,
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

  Widget _playerTile(User player) {
    final tier = XpTier.of(player.xp);
    final position = player.position.isNotEmpty
        ? player.position
        : player.positionType;
    return CfCard(
      onTap: () => Navigator.pushNamed(
        context,
        Routes.playerDetail,
        arguments: player.id,
      ),
      child: Row(
        children: [
          Avatar(
            name: player.fullName,
            imageUrl: player.avatarUrl,
            radius: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.fullName.isEmpty ? 'Player' : player.fullName,
                  style: AppText.cardTitle,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (position.isNotEmpty) position,
                    tier.title,
                  ].join('  •  '),
                  style: AppText.smallDim,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          XpStar(
            size: 18,
            color: _hexColor(tier.starColor),
          ),
          const SizedBox(width: 4),
          Text(
            player.xp.toString(),
            style: const TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppColors.gold,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right,
              color: AppColors.textMuted, size: 20),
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
