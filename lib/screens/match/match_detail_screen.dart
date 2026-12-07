import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Match detail — mirrors the website's /match/[matchId] page
/// (and MatchDetailModal): score, teams, lineups, player stats / XP
/// and MOTM.
///
/// Endpoints (verified against ChampionFootballer-server):
///   GET /matches/{id}              -> { match: { leagueId, date,
///     homeTeamName, awayTeamName, homeTeamGoals, awayTeamGoals,
///     status, league, homeTeamUsers[], awayTeamUsers[] } }
///   GET /matches/{id}/stats        -> { stats: [{ userId, goals,
///     assists, cleanSheets, xp_awarded, user }] }
///   GET /matches/{id}/votes        -> { votes: { playerId: count },
///     userVote }
///   GET /matches/{id}/captain-picks -> captain picks for the match
///   POST /matches/{id}/availability { available } -> set my availability
class MatchDetailScreen extends StatefulWidget {
  const MatchDetailScreen({super.key, required this.matchId});

  final String matchId;

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  Map<String, dynamic>? _match;
  List<Map<String, dynamic>> _stats = [];
  Map<String, dynamic> _votes = {};
  String? _userVote;
  String _homeCaptainId = '';
  String _awayCaptainId = '';
  bool? _myAvailable;
  bool _loading = true;
  String? _error;
  bool _savingAvailability = false;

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
        api.get('/matches/${widget.matchId}'),
        api.get('/matches/${widget.matchId}/stats').catchError((_) => null),
        api.get('/matches/${widget.matchId}/votes').catchError((_) => null),
        api
            .get('/matches/${widget.matchId}/captain-picks')
            .catchError((_) => null),
        api
            .get('/matches/${widget.matchId}/availability')
            .catchError((_) => null),
      ]);
      final matchData = results[0];
      final matchMap = matchData is Map<String, dynamic>
          ? (matchData['match'] as Map<String, dynamic>?)
          : null;
      if (matchMap == null) throw ApiException('Match not found');

      final statsData = results[1];
      final votesData = results[2];
      final picksData = results[3];
      final availabilityData = results[4];

      String captainId(dynamic v) {
        if (v is Map) {
          return (v['id'] ?? v['_id'] ?? v['userId'] ?? '').toString();
        }
        return (v ?? '').toString();
      }

      bool? available;
      if (availabilityData is Map<String, dynamic>) {
        final a = availabilityData['available'] ??
            availabilityData['isAvailable'] ??
            availabilityData['status'];
        if (a is bool) {
          available = a;
        } else if (a is String) {
          available = a.toLowerCase() == 'available';
        }
      }

      if (!mounted) return;
      setState(() {
        _match = matchMap;
        _stats = statsData is Map<String, dynamic>
            ? _asMaps(statsData['stats'])
            : const [];
        _votes = votesData is Map<String, dynamic>
            ? _asStringMap(votesData['votes'])
            : const {};
        _userVote = votesData is Map<String, dynamic>
            ? (votesData['userVote'] ?? votesData['votedForId'])?.toString()
            : null;
        if (picksData is Map<String, dynamic>) {
          _homeCaptainId = captainId(picksData['homeCaptainId'] ??
              picksData['homeCaptain'] ??
              picksData['home']);
          _awayCaptainId = captainId(picksData['awayCaptainId'] ??
              picksData['awayCaptain'] ??
              picksData['away']);
        }
        _myAvailable = available;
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

  static List<Map<String, dynamic>> _asMaps(dynamic v) {
    if (v is List) {
      return v
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  static Map<String, dynamic> _asStringMap(dynamic v) {
    if (v is Map) return Map<String, dynamic>.from(v);
    return const {};
  }

  String _formatDate(String raw) {
    if (raw.isEmpty) return '';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return DateFormat('d MMM yyyy, h:mm a').format(d);
  }

  Future<void> _setAvailability(bool available) async {
    setState(() => _savingAvailability = true);
    final api = context.read<ApiClient>();
    try {
      await api.post('/matches/${widget.matchId}/availability',
          body: {'available': available});
      if (!mounted) return;
      setState(() {
        _myAvailable = available;
        _savingAvailability = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(available
              ? 'You are marked available for this match'
              : 'You are marked unavailable for this match'),
          backgroundColor: AppColors.surface2,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _savingAvailability = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppColors.error),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingAvailability = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(e.toString()), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _match;
    return Scaffold(
      appBar: AppBar(title: const Text('MATCH DETAILS')),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const LoadingView(message: 'Loading match...')
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : match == null
                    ? const EmptyView(message: 'Match not found')
                    : ListView(
                        children: [
                          _scoreHeader(match),
                          _actions(match),
                          const SectionHeader(title: 'Lineups'),
                          _lineup(
                            'HOME',
                            AppColors.primary,
                            _asMaps(match['homeTeamUsers']),
                            _homeCaptainId,
                          ),
                          _lineup(
                            'AWAY',
                            AppColors.away,
                            _asMaps(match['awayTeamUsers']),
                            _awayCaptainId,
                          ),
                          const SectionHeader(title: 'Player Stats'),
                          _statsTable(),
                          const SectionHeader(title: 'Man of the Match'),
                          _motm(),
                          const SizedBox(height: 24),
                        ],
                      ),
      ),
    );
  }

  Widget _scoreHeader(Map<String, dynamic> match) {
    final home = (match['homeTeamName'] ?? 'Home').toString();
    final away = (match['awayTeamName'] ?? 'Away').toString();
    final homeGoals = match['homeTeamGoals'];
    final awayGoals = match['awayTeamGoals'];
    final hasScore = homeGoals != null && awayGoals != null;
    final status = (match['status'] ?? '').toString();
    final leagueName =
        match['league'] is Map ? ((match['league'] as Map)['name'] ?? '').toString() : '';
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          if (leagueName.isNotEmpty)
            Text(leagueName.toUpperCase(), style: AppText.smallDim),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(home,
                    textAlign: TextAlign.center, style: AppText.cardTitle),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  hasScore ? '$homeGoals - $awayGoals' : 'vs',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: AppColors.text),
                ),
              ),
              Expanded(
                child: Text(away,
                    textAlign: TextAlign.center, style: AppText.cardTitle),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            [
              _formatDate((match['date'] ?? '').toString()),
              if (status.isNotEmpty) status,
              if ((match['location'] ?? '').toString().isNotEmpty)
                (match['location'] ?? '').toString(),
            ].where((s) => s.isNotEmpty).join('  •  '),
            style: AppText.smallDim,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _actions(Map<String, dynamic> match) {
    final leagueId = (match['leagueId'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pushNamed(
                      context, Routes.matchPlay,
                      arguments: widget.matchId),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('PLAY MATCH'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pushNamed(
                      context, Routes.matchEdit,
                      arguments: widget.matchId),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('EDIT MATCH'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text('My availability', style: AppText.cardTitle),
              ),
              if (_savingAvailability)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.primary),
                )
              else
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                        value: true, label: Text('Available')),
                    ButtonSegment(
                        value: false, label: Text('Unavailable')),
                  ],
                  selected: _myAvailable == null ? {} : {_myAvailable!},
                  onSelectionChanged: (s) => _setAvailability(s.first),
                  style: ButtonStyle(
                    backgroundColor:
                        WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return AppColors.primary;
                      }
                      return AppColors.surface2;
                    }),
                    foregroundColor:
                        WidgetStateProperty.all(AppColors.text),
                  ),
                ),
            ],
          ),
          if (leagueId.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => Navigator.pushNamed(
                    context, Routes.leagueDetail,
                    arguments: leagueId),
                child: const Text('VIEW LEAGUE'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _lineup(String label, Color color, List<Map<String, dynamic>> users,
      String captainId) {
    return CfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(label, style: AppText.sectionTitle),
              const Spacer(),
              Text('${users.length} players', style: AppText.smallDim),
            ],
          ),
          const SizedBox(height: 8),
          if (users.isEmpty)
            const Text('No players selected yet', style: AppText.dim)
          else
            ...users.map((u) {
              final user = User.fromJson(u);
              final id = (u['id'] ?? u['_id'] ?? '').toString();
              final isCaptain = captainId.isNotEmpty && id == captainId;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Avatar(
                        name: user.fullName,
                        imageUrl: user.avatarUrl,
                        radius: 16),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          user.fullName.isEmpty ? 'Player' : user.fullName,
                          style: AppText.cardTitle),
                    ),
                    if (user.position.isNotEmpty)
                      Text(user.position, style: AppText.smallDim),
                    if (isCaptain) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('CAPTAIN',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _statsTable() {
    if (_stats.isEmpty) {
      return const EmptyView(
          message: 'No player stats submitted yet',
          icon: Icons.bar_chart_outlined);
    }
    return CfCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _statRow(
              isHeader: true,
              player: 'PLAYER',
              goals: 'G',
              assists: 'A',
              cleanSheets: 'CS',
              xp: 'XP'),
          const Divider(height: 1),
          ..._stats.map((s) {
            final userMap =
                s['user'] is Map ? Map<String, dynamic>.from(s['user'] as Map) : null;
            final user = userMap != null
                ? User.fromJson(userMap)
                : User(id: (s['userId'] ?? s['user_id'] ?? '').toString());
            final xp = s['xp_awarded'] ?? s['xpAwarded'] ?? s['xp'] ?? 0;
            return _statRow(
              player: user.fullName.isEmpty ? 'Player' : user.fullName,
              goals: '${s['goals'] ?? 0}',
              assists: '${s['assists'] ?? 0}',
              cleanSheets: '${s['cleanSheets'] ?? s['cleanSheet'] ?? 0}',
              xp: '$xp',
              avatarUrl: user.avatarUrl,
              name: user.fullName,
            );
          }),
        ],
      ),
    );
  }

  Widget _statRow({
    bool isHeader = false,
    required String player,
    required String goals,
    required String assists,
    required String cleanSheets,
    required String xp,
    String avatarUrl = '',
    String name = '',
  }) {
    final style = isHeader ? AppText.smallDim : AppText.cardTitle;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (!isHeader) ...[
                  Avatar(name: name, imageUrl: avatarUrl, radius: 14),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(player,
                      overflow: TextOverflow.ellipsis, style: style),
                ),
              ],
            ),
          ),
          _statCell(goals, style),
          _statCell(assists, style),
          _statCell(cleanSheets, style),
          SizedBox(
            width: 48,
            child: Text(xp,
                textAlign: TextAlign.center,
                style: isHeader
                    ? style
                    : style.copyWith(color: AppColors.gold)),
          ),
        ],
      ),
    );
  }

  Widget _statCell(String value, TextStyle style) {
    return SizedBox(
      width: 36,
      child: Text(value, textAlign: TextAlign.center, style: style),
    );
  }

  Widget _motm() {
    if (_votes.isEmpty) {
      return const EmptyView(
          message: 'No MOTM votes yet', icon: Icons.how_to_vote_outlined);
    }
    var topId = '';
    var topVotes = -1;
    _votes.forEach((id, v) {
      final count = v is num
          ? v.toInt()
          : int.tryParse(v?.toString() ?? '') ?? 0;
      if (count > topVotes) {
        topVotes = count;
        topId = id;
      }
    });
    final allUsers = <Map<String, dynamic>>[
      ..._asMaps(_match?['homeTeamUsers']),
      ..._asMaps(_match?['awayTeamUsers']),
    ];
    final topMap = allUsers.firstWhere(
      (u) => (u['id'] ?? u['_id'] ?? '').toString() == topId,
      orElse: () => {},
    );
    final topUser = topMap.isEmpty ? null : User.fromJson(topMap);
    final name = topUser == null
        ? 'Player'
        : (topUser.fullName.isEmpty ? 'Player' : topUser.fullName);
    final isMe = _userVote != null && _userVote == topId;
    return CfCard(
      child: Row(
        children: [
          Avatar(
              name: name,
              imageUrl: topUser?.avatarUrl ?? '',
              radius: 22,
              backgroundColor: AppColors.gold.withOpacity(0.2)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppText.cardTitle),
                Text(
                  '$topVotes ${topVotes == 1 ? 'vote' : 'votes'}'
                  '${isMe ? '  •  you voted for this player' : ''}',
                  style: AppText.smallDim,
                ),
              ],
            ),
          ),
          const Icon(Icons.emoji_events_outlined, color: AppColors.gold),
        ],
      ),
    );
  }
}
