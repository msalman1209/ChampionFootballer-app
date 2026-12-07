import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// League detail — mirrors the website's /league/[id] page:
/// league header (name, invite code, members), a season selector,
/// the league table (rank, player, matches played, total XP, average
/// XP), the members list and the matches list.
///
/// Endpoints (verified against ChampionFootballer-server):
///   GET /leagues/{id}                    -> { league: { name, inviteCode,
///     members[], seasons[], currentSeason, administrators, isAdmin } }
///   GET /leagues/{id}/xp?seasonId=       -> { xp: {userId: total},
///     avg: {userId: average}, match_counts: {userId: played} }
///   GET /leagues/{id}/matches?seasonId=  -> { matches: [...] }
///   GET /leagues/{id}/seasons            -> seasons list
class LeagueDetailScreen extends StatefulWidget {
  const LeagueDetailScreen({super.key, required this.leagueId});

  final String leagueId;

  @override
  State<LeagueDetailScreen> createState() => _LeagueDetailScreenState();
}

class _LeagueDetailScreenState extends State<LeagueDetailScreen> {
  Map<String, dynamic>? _league;
  List<User> _members = [];
  List<Map<String, dynamic>> _seasons = [];
  Map<String, dynamic> _xp = {};
  Map<String, dynamic> _avg = {};
  Map<String, dynamic> _matchCounts = {};
  List<Map<String, dynamic>> _matches = [];
  String _seasonId = '';
  bool _loading = true;
  String? _error;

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
        api.get('/leagues/${widget.leagueId}'),
        api.get('/leagues/${widget.leagueId}/xp',
            query: _seasonId.isEmpty ? null : {'seasonId': _seasonId}),
        api.get('/leagues/${widget.leagueId}/matches',
            query: {'all': '1', if (_seasonId.isNotEmpty) 'seasonId': _seasonId}),
        api.get('/leagues/${widget.leagueId}/seasons').catchError((_) => null),
      ]);
      final leagueData = results[0];
      final xpData = results[1];
      final matchesData = results[2];
      final seasonsData = results[3];

      final leagueMap = leagueData is Map<String, dynamic>
          ? (leagueData['league'] as Map<String, dynamic>?)
          : null;
      if (leagueMap == null) throw ApiException('League not found');

      final members = _asMaps(leagueMap['members'])
          .map((m) => User.fromJson(m))
          .toList();
      var seasons = _asMaps(leagueMap['seasons']);
      if (seasons.isEmpty) {
        if (seasonsData is Map<String, dynamic>) {
          seasons = _asMaps(seasonsData['seasons']);
        } else {
          seasons = _asMaps(seasonsData);
        }
      }

      if (!mounted) return;
      setState(() {
        _league = leagueMap;
        _members = members;
        _seasons = seasons;
        _xp = _asStringMap(xpData is Map<String, dynamic> ? xpData['xp'] : null);
        _avg = _asStringMap(
            xpData is Map<String, dynamic> ? xpData['avg'] : null);
        _matchCounts = _asStringMap(
            xpData is Map<String, dynamic> ? xpData['match_counts'] : null);
        _matches = _asMaps(matchesData is Map<String, dynamic>
            ? matchesData['matches']
            : matchesData);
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

  int _xpOf(String userId) {
    final v = _xp[userId];
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  double _avgOf(String userId) {
    final v = _avg[userId];
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  int _playedOf(String userId) {
    final v = _matchCounts[userId];
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  String _formatDate(String raw) {
    if (raw.isEmpty) return '';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return DateFormat('d MMM yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text((_league?['name'] ?? 'LEAGUE').toString().toUpperCase()),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const LoadingView(message: 'Loading league...')
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : ListView(
                    children: [
                      _header(),
                      if (_seasons.isNotEmpty) _seasonPicker(),
                      const SectionHeader(title: 'League Table'),
                      _table(),
                      const SectionHeader(title: 'Members'),
                      if (_members.isEmpty)
                        const EmptyView(
                            message: 'No members yet',
                            icon: Icons.group_outlined)
                      else
                        ..._members.map(_memberTile),
                      const SectionHeader(title: 'Matches'),
                      if (_matches.isEmpty)
                        const EmptyView(
                            message: 'No matches yet',
                            icon: Icons.sports_soccer_outlined)
                      else
                        ..._matches.map(_matchTile),
                      const SizedBox(height: 24),
                    ],
                  ),
      ),
    );
  }

  Widget _header() {
    final league = _league!;
    final inviteCode = (league['inviteCode'] ?? '').toString();
    final currentSeason = league['currentSeason'];
    final seasonName = currentSeason is Map
        ? (currentSeason['name'] ?? '').toString()
        : '';
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(league['name']?.toString() ?? '',
              style: AppText.pageTitle),
          const SizedBox(height: 8),
          Text(
            [
              if (seasonName.isNotEmpty) seasonName,
              '${_members.length} ${_members.length == 1 ? 'Member' : 'Members'}',
              '${_matches.length} ${_matches.length == 1 ? 'Match' : 'Matches'}',
            ].join('  •  '),
            style: AppText.dim,
          ),
          if (inviteCode.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Invite Code: ', style: AppText.dim),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    inviteCode,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: AppColors.gold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _seasonPicker() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DropdownButtonFormField<String>(
        value: _seasonId,
        decoration: const InputDecoration(labelText: 'Season'),
        items: [
          const DropdownMenuItem(value: '', child: Text('All Seasons')),
          ..._seasons.map((s) {
            final id = (s['id'] ?? s['_id'] ?? '').toString();
            final label = (s['name'] ??
                    (s['seasonNumber'] != null
                        ? 'Season ${s['seasonNumber']}'
                        : 'Season'))
                .toString();
            return DropdownMenuItem(value: id, child: Text(label));
          }),
        ],
        onChanged: (v) {
          setState(() => _seasonId = v ?? '');
          _load();
        },
      ),
    );
  }

  Widget _table() {
    final rows = List<User>.of(_members)
      ..sort((a, b) => _xpOf(b.id).compareTo(_xpOf(a.id)));
    if (rows.isEmpty) {
      return const EmptyView(
          message: 'No players in the table yet',
          icon: Icons.leaderboard_outlined);
    }
    return CfCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _tableRow(
            isHeader: true,
            rank: '#',
            player: 'PLAYER',
            played: 'P',
            xp: 'XP',
            avg: 'AVG',
          ),
          const Divider(height: 1),
          ...rows.asMap().entries.map((e) {
            final rank = e.key + 1;
            final user = e.value;
            return _tableRow(
              rank: '$rank',
              player: user.fullName.isEmpty ? 'Player' : user.fullName,
              played: '${_playedOf(user.id)}',
              xp: '${_xpOf(user.id)}',
              avg: _avgOf(user.id).toStringAsFixed(1),
              avatarUrl: user.avatarUrl,
              name: user.fullName,
            );
          }),
        ],
      ),
    );
  }

  Widget _tableRow({
    bool isHeader = false,
    required String rank,
    required String player,
    required String played,
    required String xp,
    required String avg,
    String avatarUrl = '',
    String name = '',
  }) {
    final style = isHeader ? AppText.smallDim : AppText.cardTitle;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(rank,
                textAlign: TextAlign.center, style: style),
          ),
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
          SizedBox(
              width: 32,
              child: Text(played, textAlign: TextAlign.center, style: style)),
          SizedBox(
              width: 52,
              child: Text(xp,
                  textAlign: TextAlign.center,
                  style: isHeader
                      ? style
                      : style.copyWith(color: AppColors.gold))),
          SizedBox(
              width: 44,
              child: Text(avg, textAlign: TextAlign.center, style: style)),
        ],
      ),
    );
  }

  Widget _memberTile(User user) {
    final xp = _xpOf(user.id);
    return CfCard(
      onTap: () => Navigator.pushNamed(context, Routes.playerDetail,
          arguments: user.id),
      child: Row(
        children: [
          Avatar(name: user.fullName, imageUrl: user.avatarUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.fullName.isEmpty ? 'Player' : user.fullName,
                    style: AppText.cardTitle),
                if (user.position.isNotEmpty)
                  Text(user.position, style: AppText.smallDim),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const XpStar(size: 16),
              const SizedBox(width: 4),
              Text('$xp XP',
                  style: AppText.cardTitle.copyWith(color: AppColors.gold)),
            ],
          ),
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
    final score = homeGoals != null && awayGoals != null
        ? '$homeGoals - $awayGoals'
        : 'vs';
    final status = (m['status'] ?? '').toString();
    final isResult = status.toUpperCase().contains('RESULT') ||
        status.toUpperCase().contains('PUBLISHED') ||
        (homeGoals != null && awayGoals != null);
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
              score,
              style: const TextStyle(
                  fontWeight: FontWeight.w800, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}
