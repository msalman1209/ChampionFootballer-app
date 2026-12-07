import 'package:flutter/material.dart' hide Badge;
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../rewards/rewards_screen.dart';

/// Trophy Room — mirrors the website (web: src/app/trophy-room/page.tsx).
///
///   GET /leagues                                    league picker
///   GET /leagues/{leagueId}/seasons               season picker
///   GET /leagues/trophy-room?leagueId&seasonId    trophy winners
///   GET /players/{playerId}/trophies              my trophies (all leagues)
///   GET /users/me/achievements                    my achievements badges
///
/// Trophy winners come back as { success, trophyWinners: [{ title, winner,
/// winnerId, leagueId, leagueName, seasonId, seasonName, awardedAt }],
/// lastUpdatedAt, backendTotalXP }.
class TrophyRoomScreen extends StatefulWidget {
  const TrophyRoomScreen({super.key});

  @override
  State<TrophyRoomScreen> createState() => _TrophyRoomScreenState();
}

/// Trophy definitions (website: `topTrophies` / `bottomTrophies` in
/// src/app/trophy-room/page.tsx). Trophy images are app assets on the
/// website; here the trophy is drawn as an emoji-events icon in the
/// trophy colour.
const List<Map<String, dynamic>> _kTrophyMetas = [
  {
    'title': "League Champion",
    'description': 'First Place Player In The League Table',
    'color': 0xFFFFD700,
    'top': true,
  },
  {
    'title': "Ballon D'or",
    'description': 'Player With The Most MOTM Votes',
    'color': 0xFFFF8C00,
    'top': true,
  },
  {
    'title': 'Runner-Up',
    'description': 'Second Place Player In The League Table',
    'color': 0xFFCCCCCC,
    'top': true,
  },
  {
    'title': 'Golden Boot',
    'description': 'Player With The Highest Number Of Goals Scored',
    'color': 0xFF00FF85,
    'top': false,
  },
  {
    'title': 'King Playmaker',
    'description': 'Player With The Highest Number Of Goals Assisted',
    'color': 0xFFFF007F,
    'top': false,
  },
  {
    'title': 'Legendary Shield',
    'description':
        'Player With The Highest Number Of Defensive Impact Votes',
    'color': 0xFF1E5B84,
    'top': false,
  },
  {
    'title': 'Dark Horse',
    'description':
        'Player Outside Of The Top 3 League Position With The Highest Frequency Of MOTM Votes',
    'color': 0xFFE10600,
    'top': false,
  },
  {
    'title': 'Star Keeper',
    'description': 'Player With The Highest Number Of Clean Sheets',
    'color': 0xFF00D1C1,
    'top': false,
  },
];

/// Trophy-room achievement badge definitions (website: `computeBadges` in
/// src/app/trophy-room/page.tsx). Same badge ids as Rewards, different
/// titles / XP values.
const List<Map<String, dynamic>> _kAchievementMetas = [
  {
    'id': 'hat_trick_3_matches',
    'title': 'Triple Treat',
    'description':
        'Score 3 hat-tricks within 3 matches in a single season',
    'xp': 150,
  },
  {
    'id': 'captain_5_wins',
    'title': "Captain's 5 Wins",
    'description': 'Winning as a captain in 5 matches in a single season',
    'xp': 150,
  },
  {
    'id': 'assist_10_consecutive',
    'title': 'Assist Streak x10',
    'description': 'Assist in 10 consecutive matches in a single season',
    'xp': 200,
  },
  {
    'id': 'scoring_10_consecutive',
    'title': 'Scoring Streak x10',
    'description': 'Scoring in 10 consecutive matches in a single season',
    'xp': 250,
  },
  {
    'id': 'captain_performance_3',
    'title': "Captain's Picks x3",
    'description':
        'Being voted +Mentality player or Defensive Impact 3 matches in a single season',
    'xp': 300,
  },
  {
    'id': 'motm_4_consecutive',
    'title': 'MOTM Streak x4',
    'description': 'Winning Man of the Match award 4 times in a single season',
    'xp': 350,
  },
  {
    'id': 'clean_sheet_5_wins',
    'title': 'Clean-Sheet Win Streak x5',
    'description': 'Keeping 5 clean sheets as a team in a single season',
    'xp': 400,
  },
  {
    'id': 'top_spot_10_matches',
    'title': 'Top Spot x10 Matches',
    'description': 'Finishing top of the league in 10 matches in a season',
    'xp': 450,
  },
  {
    'id': 'consecutive_10_victories',
    'title': '10 In A Row',
    'description': 'Winning in 10 consecutive matches in a single season',
    'xp': 500,
  },
];

class _Trophy {
  _Trophy({
    required this.title,
    required this.description,
    required this.color,
    required this.isTop,
    this.winner,
    this.winnerId,
    this.leagueName,
    this.seasonName,
    this.awardedAt,
  });

  final String title;
  final String description;
  final Color color;
  final bool isTop;
  final String? winner;
  final String? winnerId;
  final String? leagueName;
  final String? seasonName;
  final String? awardedAt;
}

class _Season {
  _Season({required this.id, required this.name, this.isActive = false});

  factory _Season.fromJson(Map<String, dynamic> m) {
    return _Season(
      id: (m['id'] ?? m['_id'] ?? '').toString(),
      name: (m['name'] ?? m['seasonName'] ?? '').toString(),
      isActive: m['isActive'] == true,
    );
  }

  final String id;
  final String name;
  final bool isActive;
}

class _TrophyRoomScreenState extends State<TrophyRoomScreen> {
  bool _loading = true;
  String? _error;
  List<League> _leagues = const [];
  String? _leagueId;
  List<_Season> _seasons = const [];
  String _seasonId = 'all';
  List<_Trophy> _trophies = const [];
  List<_Trophy> _myTrophies = const [];
  List<Badge> _myBadges = const [];
  int _totalXp = 0;

  @override
  void initState() {
    super.initState();
    _loadLeagues();
  }

  String _normTitle(String title) =>
      title.trim().toLowerCase().replaceAll('’', "'");

  Map<String, dynamic>? _metaFor(String title) {
    final norm = _normTitle(title);
    for (final meta in _kTrophyMetas) {
      if (_normTitle(meta['title'] as String) == norm) return meta;
    }
    return null;
  }

  Future<void> _loadLeagues() async {
    final api = context.read<ApiClient>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await api.get('/leagues');
      final list = _leagueList(data);
      if (!mounted) return;
      setState(() {
        _leagues = list;
        _leagueId = list.isNotEmpty ? list.first.id : null;
        _loading = false;
      });
      if (_leagueId != null) {
        await _loadSeasonsAndWinners();
        await _loadMine();
      }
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

  List<League> _leagueList(dynamic data) {
    List list = const [];
    if (data is Map<String, dynamic>) {
      if (data['leagues'] is List) list = data['leagues'] as List;
      if (data['data'] is List) list = data['data'] as List;
    } else if (data is List) {
      list = data;
    }
    return list
        .whereType<Map>()
        .map((e) => League.fromJson(Map<String, dynamic>.from(e)))
        .where((l) => l.id.isNotEmpty)
        .toList();
  }

  Future<void> _loadSeasonsAndWinners() async {
    final api = context.read<ApiClient>();
    final leagueId = _leagueId;
    if (leagueId == null) return;
    try {
      final data = await api.get('/leagues/$leagueId/seasons');
      final raw = data is Map<String, dynamic> ? data['seasons'] : null;
      final seasons = <_Season>[];
      if (raw is List) {
        for (final entry in raw) {
          if (entry is Map) {
            seasons.add(_Season.fromJson(Map<String, dynamic>.from(entry)));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _seasons = seasons;
        final active = seasons.where((s) => s.isActive).toList();
        if (_seasonId != 'all' &&
            !seasons.any((s) => s.id == _seasonId)) {
          _seasonId = 'all';
        } else if (_seasonId == 'all' && active.isNotEmpty) {
          _seasonId = active.first.id;
        }
      });
    } catch (_) {
      // Seasons are optional: winners still load without a season filter.
      if (mounted) setState(() => _seasons = const []);
    }
    await _loadWinners();
  }

  Future<void> _loadWinners() async {
    final api = context.read<ApiClient>();
    final leagueId = _leagueId;
    if (leagueId == null) return;
    setState(() => _loading = true);
    try {
      final query = <String, dynamic>{'leagueId': leagueId, 'refresh': '1'};
      if (_seasonId != 'all') query['seasonId'] = _seasonId;
      final data = await api.get('/leagues/trophy-room', query: query);
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final winners = <_Trophy>[];
      final raw = map['trophyWinners'];
      final byTitle = <String, Map<String, dynamic>>{};
      if (raw is List) {
        for (final entry in raw) {
          if (entry is Map) {
            final m = Map<String, dynamic>.from(entry);
            byTitle[_normTitle((m['title'] ?? '').toString())] = m;
          }
        }
      }
      for (final meta in _kTrophyMetas) {
        final title = meta['title'] as String;
        final w = byTitle[_normTitle(title)];
        winners.add(_Trophy(
          title: title,
          description: meta['description'] as String,
          color: Color(meta['color'] as int),
          isTop: meta['top'] as bool,
          winner: w?['winner']?.toString(),
          winnerId: w?['winnerId']?.toString(),
          leagueName: w?['leagueName']?.toString(),
          seasonName: w?['seasonName']?.toString(),
          awardedAt: w?['awardedAt']?.toString() ??
              w?['awardedOn']?.toString(),
        ));
      }
      if (!mounted) return;
      setState(() {
        _trophies = winners;
        _loading = false;
        _error = null;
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

  Future<void> _loadMine() async {
    final api = context.read<ApiClient>();
    final auth = context.read<AuthService>();
    final userId = auth.user?.id ?? '';
    // My trophies across all leagues.
    if (userId.isNotEmpty) {
      try {
        final data = await api.get('/players/$userId/trophies');
        final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
        final raw = map['data'] is Map ? map['data']['trophies'] : null;
        final mine = <_Trophy>[];
        if (raw is Map) {
          raw.forEach((title, entries) {
            if (entries is List) {
              for (final entry in entries) {
                if (entry is! Map) continue;
                final m = Map<String, dynamic>.from(entry);
                final meta = _metaFor(title.toString());
                mine.add(_Trophy(
                  title: title.toString(),
                  description: meta?['description'] as String? ?? '',
                  color: meta != null
                      ? Color(meta['color'] as int)
                      : AppColors.gold,
                  isTop: false,
                  winner: auth.user?.fullName,
                  winnerId: userId,
                  leagueName: m['leagueName']?.toString(),
                  seasonName: m['seasonName']?.toString(),
                  awardedAt: m['awardedAt']?.toString(),
                ));
              }
            }
          });
        }
        if (mounted) setState(() => _myTrophies = mine);
      } catch (_) {
        // My trophies are a bonus section; failures stay silent.
      }
    }
    // My achievements badges (same merge as Rewards).
    try {
      final data = await api.get('/users/me/achievements');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      if (map['totalXP'] is num) {
        _totalXp = (map['totalXP'] as num).toInt();
      }
      final serverBadges = <String, Badge>{};
      if (map['badges'] is List) {
        for (final entry in map['badges'] as List) {
          if (entry is Map) {
            final b = Badge.fromJson(Map<String, dynamic>.from(entry));
            serverBadges[b.id] = b;
          }
        }
      }
      final totalXp = auth.user?.xp ?? _totalXp;
      final merged = _kAchievementMetas.map((meta) {
        final id = meta['id'] as String;
        final server = serverBadges[id];
        return Badge(
          id: id,
          title: meta['title'] as String,
          description: meta['description'] as String,
          xp: server != null && server.xp > 0 ? server.xp : meta['xp'] as int,
          count: server?.count ?? 0,
          unlocked: server?.unlocked ?? false,
          progressText: server?.progressText ?? '',
        );
      }).toList();
      // Rising Star: total XP across all matches and leagues.
      merged.insert(
        0,
        Badge(
          id: 'rising_xp',
          title: 'Rising Star',
          description: 'Your total XP across all matches and leagues.',
          xp: totalXp,
          count: 0,
          unlocked: true,
        ),
      );
      if (mounted) setState(() => _myBadges = merged);
    } catch (_) {
      // Achievements section is optional on this page.
    }
  }

  Future<void> _onLeagueChanged(String? id) async {
    if (id == null || id == _leagueId) return;
    setState(() {
      _leagueId = id;
      _seasonId = 'all';
      _trophies = const [];
    });
    await _loadSeasonsAndWinners();
  }

  Future<void> _onSeasonChanged(String? id) async {
    if (id == null) return;
    setState(() => _seasonId = id);
    await _loadWinners();
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
      child: Text(title.toUpperCase(), style: AppText.sectionTitle),
    );
  }

  Widget _trophyCard(_Trophy trophy, {required bool large}) {
    final hasWinner =
        trophy.winner != null && trophy.winner!.trim().isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.emoji_events,
            size: large ? 64 : 44,
            color: trophy.color,
          ),
          const SizedBox(height: 10),
          Text(
            trophy.title,
            textAlign: TextAlign.center,
            style: AppText.cardTitle.copyWith(
              fontSize: large ? 16 : 14,
              color: trophy.color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            trophy.description,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.smallDim,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              hasWinner ? trophy.winner! : 'No winner yet',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.smallDim.copyWith(
                color: hasWinner ? AppColors.text : AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trophy.leagueName != null || trophy.seasonName != null) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (trophy.leagueName != null) trophy.leagueName!,
                if (trophy.seasonName != null) trophy.seasonName!,
              ].join('  •  '),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.smallDim,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = _trophies.where((t) => t.isTop).toList();
    final bottom = _trophies.where((t) => !t.isTop).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('TROPHY ROOM')),
      body: _loading && _trophies.isEmpty && _leagues.isEmpty
          ? const LoadingView(message: 'Loading trophy room...')
          : _error != null && _trophies.isEmpty
              ? ErrorView(message: _error!, onRetry: _loadLeagues)
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // League + season filters (website dropdowns).
                      Row(
                        children: [
                          Expanded(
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
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _seasonId,
                              decoration: const InputDecoration(
                                labelText: 'Season',
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: 'all',
                                  child: Text('All Seasons'),
                                ),
                                ..._seasons.map((s) => DropdownMenuItem(
                                      value: s.id,
                                      child: Text(
                                        s.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )),
                              ],
                              onChanged: _onSeasonChanged,
                            ),
                          ),
                        ],
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 24),
                        const LoadingView(message: 'Loading trophies...'),
                      ] else if (_trophies.isEmpty) ...[
                        const SizedBox(height: 24),
                        const EmptyView(
                          message: 'No trophies for this league yet.',
                          icon: Icons.emoji_events_outlined,
                        ),
                      ] else ...[
                        _sectionTitle('Top Trophies'),
                        ...top.map((t) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _trophyCard(t, large: true),
                            )),
                        _sectionTitle('More Trophies'),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.72,
                          ),
                          itemCount: bottom.length,
                          itemBuilder: (context, index) =>
                              _trophyCard(bottom[index], large: false),
                        ),
                      ],
                      // My trophies across all leagues.
                      if (_myTrophies.isNotEmpty) ...[
                        _sectionTitle('My Trophies'),
                        ..._myTrophies.map((t) => CfCard(
                              child: Row(
                                children: [
                                  Icon(Icons.emoji_events,
                                      color: t.color, size: 28),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(t.title,
                                            style: AppText.cardTitle),
                                        Text(
                                          [
                                            if (t.leagueName != null)
                                              t.leagueName!,
                                            if (t.seasonName != null)
                                              t.seasonName!,
                                          ].join('  •  '),
                                          style: AppText.smallDim,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (t.awardedAt != null &&
                                      t.awardedAt!.isNotEmpty)
                                    Text(
                                      t.awardedAt!.substring(
                                          0,
                                          t.awardedAt!.length >= 10
                                              ? 10
                                              : t.awardedAt!.length),
                                      style: AppText.smallDim,
                                    ),
                                ],
                              ),
                            )),
                      ],
                      // My achievements (red-circle medals, same as Rewards).
                      if (_myBadges.isNotEmpty) ...[
                        _sectionTitle('My Achievements'),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 0.8,
                          ),
                          itemCount: _myBadges.length,
                          itemBuilder: (context, index) {
                            final badge = _myBadges[index];
                            final isRising = badge.id == 'rising_xp';
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                RewardMedal(
                                  xp: badge.xp,
                                  unlocked: badge.unlocked,
                                  size: 64,
                                  backgroundColor: isRising
                                      ? AppColors.blue
                                      : null,
                                  textColor: isRising
                                      ? Colors.white
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  badge.title,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.smallDim.copyWith(
                                    color: AppColors.text,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (!isRising)
                                  Text(
                                    badge.unlocked
                                        ? 'x${badge.count}'
                                        : 'Locked',
                                    style: AppText.smallDim.copyWith(
                                      color: badge.unlocked
                                          ? AppColors.success
                                          : AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}
