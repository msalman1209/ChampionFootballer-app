import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Leaderboard — mirrors the website
/// (web: src/app/leader-board/page.tsx +
///  src/app/leader-board/_compnents/page.tsx).
///
///   GET /auth/status                       user's leagues + adminLeagues
///   GET /leagues/{leagueId}?includeMatches=0   registered member ids
///   GET /leaderboard?metric&leagueId&limit=5&refresh=1
///       -> { players: [{ id, name, positionType, profilePicture, value }] }
/// Metrics: goals, assists, motm, impact, mentality, cleanSheet.
/// Guests and non-members are filtered out, exactly like the website.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

const List<Map<String, String>> _kMetrics = [
  {'key': 'goals', 'label': 'Goals'},
  {'key': 'assists', 'label': 'Assists'},
  {'key': 'motm', 'label': 'MOTM'},
  {'key': 'impact', 'label': 'Impact'},
  {'key': 'mentality', 'label': 'Mentality'},
  {'key': 'cleanSheet', 'label': 'Clean Sheet'},
];

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  bool _loadingLeagues = true;
  bool _loading = false;
  String? _error;
  List<League> _leagues = const [];
  String? _leagueId;
  String _metric = 'goals';
  Set<String>? _memberIds;
  List<RankedPlayer> _players = const [];

  @override
  void initState() {
    super.initState();
    _loadLeagues();
  }

  Future<void> _loadLeagues() async {
    final api = context.read<ApiClient>();
    setState(() {
      _loadingLeagues = true;
      _error = null;
    });
    try {
      final data = await api.get('/auth/status');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final user = map['user'] is Map
          ? Map<String, dynamic>.from(map['user'] as Map)
          : <String, dynamic>{};
      final adminLeagues = <Map<String, dynamic>>[];
      if (user['adminLeagues'] is List) {
        adminLeagues.addAll((user['adminLeagues'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e)));
      }
      if (user['administeredLeagues'] is List) {
        adminLeagues.addAll((user['administeredLeagues'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e)));
      }
      final rawLeagues = <Map<String, dynamic>>[];
      if (user['leagues'] is List) {
        rawLeagues.addAll((user['leagues'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e)));
      }
      rawLeagues.addAll(adminLeagues);
      final byId = <String, League>{};
      for (final raw in rawLeagues) {
        final league = League.fromJson(raw);
        if (league.id.isEmpty) continue;
        byId.putIfAbsent(league.id, () => league);
      }
      final leagues = byId.values
          .where((l) => l.id.isNotEmpty)
          .toList()
        ..sort((a, b) {
          final ta = DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch ??
              _idTimestamp(a.id);
          final tb = DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch ??
              _idTimestamp(b.id);
          if (ta != tb) return tb.compareTo(ta);
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      // Keep the admin flag out of the model; it is not rendered here.
      if (!mounted) return;
      setState(() {
        _leagues = leagues;
        _leagueId = leagues.isNotEmpty ? leagues.first.id : null;
        _loadingLeagues = false;
      });
      if (_leagueId != null) {
        await _loadMembersAndBoard();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loadingLeagues = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingLeagues = false;
      });
    }
  }

  /// Timestamp encoded in a Mongo ObjectId (first 4 bytes), like the web.
  int _idTimestamp(String id) {
    if (RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id)) {
      return (int.tryParse(id.substring(0, 8), radix: 16) ?? 0) * 1000;
    }
    return 0;
  }

  Future<void> _loadMembersAndBoard() async {
    final api = context.read<ApiClient>();
    final leagueId = _leagueId;
    if (leagueId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Registered members (guests are excluded from the board).
      try {
        final data =
            await api.get('/leagues/$leagueId', query: {'includeMatches': 0});
        final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
        final league = map['league'] is Map
            ? Map<String, dynamic>.from(map['league'] as Map)
            : map;
        final members = league['members'];
        if (members is List) {
          _memberIds = members
              .whereType<Map>()
              .map((m) => (m['id'] ?? '').toString().trim())
              .where((id) => id.isNotEmpty)
              .toSet();
        }
      } catch (_) {
        _memberIds = null;
      }
      final data = await api.get('/leaderboard', query: {
        'metric': _metric,
        'leagueId': leagueId,
        'limit': 5,
        'refresh': '1',
      });
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final raw = map['players'];
      final players = <RankedPlayer>[];
      if (raw is List) {
        for (var i = 0; i < raw.length; i++) {
          final entry = raw[i];
          if (entry is! Map) continue;
          final m = Map<String, dynamic>.from(entry);
          final id = (m['id'] ?? '').toString().trim();
          if (id.isEmpty) continue;
          final lower = id.toLowerCase();
          if (lower.startsWith('guest-') ||
              lower.contains('guest_') ||
              lower.contains('guest-')) {
            continue;
          }
          if (_memberIds != null &&
              _memberIds!.isNotEmpty &&
              !_memberIds!.contains(id)) {
            continue;
          }
          final value = m['value'] is num
              ? (m['value'] as num).toInt()
              : int.tryParse('${m['value'] ?? 0}') ?? 0;
          if (value <= 0) continue;
          players.add(RankedPlayer(
            user: User.fromJson(m),
            rank: i + 1,
            xp: value,
            matches: 0,
          ));
        }
      }
      if (!mounted) return;
      setState(() {
        _players = players;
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

  Future<void> _onLeagueChanged(String? id) async {
    if (id == null || id == _leagueId) return;
    setState(() {
      _leagueId = id;
      _players = const [];
    });
    await _loadMembersAndBoard();
  }

  void _onMetricChanged(String key) {
    if (key == _metric) return;
    setState(() => _metric = key);
    _loadMembersAndBoard();
  }

  Color _rankColor(int rank) {
    switch (rank) {
      case 1:
        return AppColors.gold;
      case 2:
        return const Color(0xFFC0C0C0);
      case 3:
        return const Color(0xFFCD7F32);
      default:
        return AppColors.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final metricLabel =
        _kMetrics.firstWhere((m) => m['key'] == _metric)['label'] ?? 'Goals';
    return Scaffold(
      appBar: AppBar(title: const Text('LEADERBOARD')),
      body: _loadingLeagues
          ? const LoadingView(message: 'Loading leagues...')
          : _error != null && _leagues.isEmpty
              ? ErrorView(message: _error!, onRetry: _loadLeagues)
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: DropdownButtonFormField<String>(
                        value: _leagueId,
                        decoration: const InputDecoration(
                          labelText: 'League',
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                        items: _leagues
                            .map((l) => DropdownMenuItem(
                                  value: l.id,
                                  child: Text(
                                    l.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: _onLeagueChanged,
                      ),
                    ),
                    // Metric chips (website metric buttons).
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _kMetrics.map((m) {
                          final selected = m['key'] == _metric;
                          return ChoiceChip(
                            label: Text(
                              m['label']!,
                              style: TextStyle(
                                fontFamily: AppTheme.fontFamily,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: selected
                                    ? Colors.white
                                    : AppColors.textDim,
                              ),
                            ),
                            selected: selected,
                            selectedColor: AppColors.primary,
                            backgroundColor: AppColors.surface2,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                            onSelected: (_) =>
                                _onMetricChanged(m['key']!),
                          );
                        }).toList(),
                      ),
                    ),
                    Expanded(
                      child: _loading
                          ? const LoadingView(
                              message: 'Loading leaderboard...')
                          : _error != null
                              ? ErrorView(
                                  message: _error!,
                                  onRetry: _loadMembersAndBoard,
                                )
                              : _players.isEmpty
                                  ? const EmptyView(
                                      message:
                                          'No players on the leaderboard for this metric yet.',
                                      icon: Icons.leaderboard_outlined,
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      itemCount: _players.length,
                                      itemBuilder: (context, index) {
                                        final player = _players[index];
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 6),
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: AppColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                  color: AppColors.border),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 12),
                                            child: Row(
                                              children: [
                                                SizedBox(
                                                  width: 32,
                                                  child: Text(
                                                    '#${player.rank}',
                                                    style: AppText.cardTitle
                                                        .copyWith(
                                                      color: _rankColor(
                                                          player.rank),
                                                    ),
                                                  ),
                                                ),
                                                Avatar(
                                                  name:
                                                      player.user.fullName,
                                                  imageUrl: player
                                                      .user.avatarUrl,
                                                  radius: 20,
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        player.user.fullName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: AppText
                                                            .cardTitle,
                                                      ),
                                                      Text(
                                                        player.user
                                                                .positionType
                                                                .isNotEmpty
                                                            ? player.user
                                                                .positionType
                                                            : (player.user
                                                                    .position
                                                                    .isNotEmpty
                                                                ? player.user
                                                                    .position
                                                                : '-'),
                                                        style:
                                                            AppText.smallDim,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.end,
                                                  children: [
                                                    Text(
                                                      '${player.xp}',
                                                      style: AppText.cardTitle
                                                          .copyWith(
                                                        color: AppColors
                                                            .primary,
                                                      ),
                                                    ),
                                                    Text(
                                                      metricLabel,
                                                      style: AppText.smallDim,
                                                    ),
                                                  ],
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
