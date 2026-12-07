import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// World Ranking — mirrors the website
/// (web: src/app/world-ranking/page.tsx + table.tsx,
///  src/lib/api.ts `fetchWorldRanking`).
///
///   GET /world-ranking?mode=total|avg&positionType&year&country&limit&fresh=1
///   -> { success, rankings: [{ id, name, position, positionType,
///        profilePicture, country, xp, totalXP, avgXP, matches, rank }],
///        years, playerRank, playerOutsideTop }
/// Each ranking item's `xp` is totalXP or avgXP depending on the mode.
class WorldRankingScreen extends StatefulWidget {
  const WorldRankingScreen({super.key});

  @override
  State<WorldRankingScreen> createState() => _WorldRankingScreenState();
}

Color _hexColor(String hex) {
  final clean = hex.replaceAll('#', '');
  if (clean.length == 6) {
    return Color(int.parse('FF$clean', radix: 16));
  }
  return AppColors.gold;
}

String _positionShort(String position) {
  final p = position.trim().toLowerCase();
  if (p.contains('goalkeeper') || p == 'gk') return 'GK';
  if (p.contains('defender') || p == 'def') return 'DEF';
  if (p.contains('midfielder') || p == 'mid') return 'MID';
  if (p.contains('forward') || p == 'fwd' || p.contains('striker')) {
    return 'FWD';
  }
  if (p.isEmpty) return '-';
  return p.length <= 3 ? p.toUpperCase() : p.substring(0, 3).toUpperCase();
}

const List<String> _kCountries = [
  'Afghanistan', 'Albania', 'Algeria', 'Argentina', 'Australia', 'Austria',
  'Bahrain', 'Bangladesh', 'Belgium', 'Brazil', 'Bulgaria', 'Canada', 'Chile',
  'China', 'Colombia', 'Croatia', 'Cyprus', 'Czech Republic', 'Denmark',
  'Egypt', 'England', 'Finland', 'France', 'Germany', 'Ghana', 'Greece',
  'Hungary', 'Iceland', 'India', 'Indonesia', 'Iran', 'Iraq', 'Ireland',
  'Italy', 'Japan', 'Jordan', 'Kenya', 'Kuwait', 'Lebanon', 'Malaysia',
  'Mexico', 'Morocco', 'Nepal', 'Netherlands', 'New Zealand', 'Nigeria',
  'Norway', 'Pakistan', 'Palestine', 'Philippines', 'Poland', 'Portugal',
  'Qatar', 'Romania', 'Russia', 'Saudi Arabia', 'Scotland', 'Serbia',
  'Singapore', 'Slovakia', 'Slovenia', 'South Africa', 'South Korea', 'Spain',
  'Sri Lanka', 'Sweden', 'Switzerland', 'Thailand', 'Tunisia', 'Turkey',
  'UAE', 'Uganda', 'Ukraine', 'USA', 'Wales',
];

class _WorldRankingScreenState extends State<WorldRankingScreen> {
  bool _loading = true;
  String? _error;
  List<RankedPlayer> _players = const [];
  List<String> _years = const [];
  int? _playerRank;
  String _mode = 'total';
  String _positionType = '';
  String _year = '';
  String _country = '';
  String _search = '';
  bool _sortByXp = false;
  int _visibleLimit = 10;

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

  double _displayXp(RankedPlayer p) {
    if (_mode == 'avg') {
      return p.averageXp > 0 ? p.averageXp : p.xp.toDouble();
    }
    return p.xp.toDouble();
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, dynamic>{'mode': _mode, 'fresh': '1'};
      if (_positionType.isNotEmpty) query['positionType'] = _positionType;
      if (_year.isNotEmpty) query['year'] = _year;
      if (_country.isNotEmpty) query['country'] = _country;
      final data = await api.get('/world-ranking', query: query);
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final raw = map['rankings'] ?? map['players'];
      final players = <RankedPlayer>[];
      if (raw is List) {
        final seen = <String>{};
        for (var i = 0; i < raw.length; i++) {
          final entry = raw[i];
          if (entry is! Map) continue;
          final p = RankedPlayer.fromJson(
              Map<String, dynamic>.from(entry), i);
          if (p.user.id.isEmpty || !seen.add(p.user.id)) continue;
          players.add(p);
        }
      }
      final years = <int>[];
      final rawYears = map['years'] ?? map['availableYears'];
      if (rawYears is List) {
        for (final y in rawYears) {
          final n = y is num ? y.toInt() : int.tryParse(y.toString());
          if (n != null && n >= 2000) years.add(n);
        }
      }
      final currentYear = DateTime.now().year;
      if (!years.contains(currentYear)) years.add(currentYear);
      years.sort((a, b) => b.compareTo(a));
      if (!mounted) return;
      setState(() {
        _players = players;
        _years = years.map((y) => y.toString()).toList();
        _playerRank = map['playerRank'] is num
            ? (map['playerRank'] as num).toInt()
            : null;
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

  List<RankedPlayer> get _visible {
    var list = _players;
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      list = list
          .where((p) => p.user.fullName.toLowerCase().contains(q))
          .toList();
    }
    if (_sortByXp) {
      list = List.of(list)
        ..sort((a, b) => _displayXp(b).compareTo(_displayXp(a)));
    }
    return list.take(_visibleLimit).toList();
  }

  int get _totalVisible {
    if (_search.trim().isEmpty) return _players.length;
    final q = _search.trim().toLowerCase();
    return _players
        .where((p) => p.user.fullName.toLowerCase().contains(q))
        .length;
  }

  Widget _modeChip(String key, String label) {
    final selected = _mode == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 12,
          color: selected ? Colors.white : AppColors.textDim,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface2,
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.border,
      ),
      onSelected: (_) {
        if (_mode == key) return;
        setState(() {
          _mode = key;
          _visibleLimit = 10;
        });
        _load();
      },
    );
  }

  Widget _filterDropdown({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Expanded(
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: InputDecoration(
          labelText: label,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        items: items,
        onChanged: (v) {
          onChanged(v);
          _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('WORLD RANKING')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _modeChip('total', 'TOTAL XP'),
                const SizedBox(width: 8),
                _modeChip('avg', 'AVERAGE XP'),
                const Spacer(),
                if (_playerRank != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'YOUR RANK: #$_playerRank',
                      style: AppText.smallDim.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                _filterDropdown(
                  label: 'Position',
                  value: _positionType,
                  items: const [
                    DropdownMenuItem(value: '', child: Text('All Position')),
                    DropdownMenuItem(
                        value: 'Defender', child: Text('Defender')),
                    DropdownMenuItem(
                        value: 'Midfielder', child: Text('Midfielder')),
                    DropdownMenuItem(
                        value: 'Forward', child: Text('Forward')),
                    DropdownMenuItem(
                        value: 'Goalkeeper', child: Text('Goalkeeper')),
                  ],
                  onChanged: (v) => setState(() {
                    _positionType = v ?? '';
                    _visibleLimit = 10;
                  }),
                ),
                const SizedBox(width: 10),
                _filterDropdown(
                  label: 'Year',
                  value: _year,
                  items: [
                    const DropdownMenuItem(value: '', child: Text('All Years')),
                    ..._years.map((y) =>
                        DropdownMenuItem(value: y, child: Text(y))),
                  ],
                  onChanged: (v) => setState(() {
                    _year = v ?? '';
                    _visibleLimit = 10;
                  }),
                ),
                const SizedBox(width: 10),
                _filterDropdown(
                  label: 'Country',
                  value: _country,
                  items: [
                    const DropdownMenuItem(
                        value: '', child: Text('All Countries')),
                    ..._kCountries.map((c) =>
                        DropdownMenuItem(value: c, child: Text(c))),
                  ],
                  onChanged: (v) => setState(() {
                    _country = v ?? '';
                    _visibleLimit = 10;
                  }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search player...',
                prefixIcon: Icon(Icons.search, color: AppColors.textMuted),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          // Table header.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                const SizedBox(
                  width: 36,
                  child: Text('#', style: AppText.smallDim),
                ),
                const Expanded(
                  child: Text('PLAYER', style: AppText.smallDim),
                ),
                const SizedBox(
                  width: 44,
                  child: Text('POS', style: AppText.smallDim),
                ),
                InkWell(
                  onTap: () =>
                      setState(() => _sortByXp = !_sortByXp),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _mode == 'avg' ? 'AVG XP' : 'XP',
                        style: AppText.smallDim.copyWith(
                          color: _sortByXp
                              ? AppColors.primary
                              : AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Icon(
                        _sortByXp
                            ? Icons.arrow_downward
                            : Icons.unfold_more,
                        size: 14,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.border, height: 1),
          Expanded(
            child: _loading
                ? const LoadingView(message: 'Loading rankings...')
                : _error != null
                    ? ErrorView(message: _error!, onRetry: _load)
                    : _visible.isEmpty
                        ? const EmptyView(
                            message: 'No players found for these filters.',
                            icon: Icons.leaderboard_outlined,
                          )
                        : ListView.builder(
                            itemCount: _visible.length +
                                (_totalVisible > _visibleLimit ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index >= _visible.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 12),
                                  child: Center(
                                    child: OutlinedButton(
                                      onPressed: () => setState(
                                          () => _visibleLimit += 10),
                                      child: const Text('SHOW MORE'),
                                    ),
                                  ),
                                );
                              }
                              final player = _visible[index];
                              final tier = XpTier.of(player.xp);
                              final xp = _displayXp(player);
                              final xpText = _mode == 'avg'
                                  ? xp.toStringAsFixed(1)
                                  : xp.toInt().toString();
                              return InkWell(
                                onTap: () {
                                  // Player detail is another screen's route.
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 10),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        child: Text(
                                          '${player.rank}',
                                          style: AppText.cardTitle,
                                        ),
                                      ),
                                      Avatar(
                                        name: player.user.fullName,
                                        imageUrl: player.user.avatarUrl,
                                        radius: 18,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    player.user.fullName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppText.cardTitle
                                                        .copyWith(fontSize: 14),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                XpStar(
                                                  size: 14,
                                                  color: _hexColor(
                                                      tier.starColor),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              [
                                                player.user.country,
                                                '${player.matches} matches',
                                              ]
                                                  .where((s) => s.isNotEmpty)
                                                  .join('  •  '),
                                              style: AppText.smallDim,
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(
                                        width: 44,
                                        child: Text(
                                          _positionShort(player.user.position
                                                  .isNotEmpty
                                              ? player.user.position
                                              : player.user.positionType),
                                          style: AppText.dim,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 64,
                                        child: Text(
                                          xpText,
                                          textAlign: TextAlign.right,
                                          style: AppText.cardTitle.copyWith(
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
