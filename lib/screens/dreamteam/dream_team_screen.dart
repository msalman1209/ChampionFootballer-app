import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Dream Team — mirrors the website's /dream-team page: the best XI
/// for a league, shown as a pitch view with player dots, plus
/// position filters.
///
/// Endpoints (verified against ChampionFootballer-server):
///   GET /leagues                       -> league picker options
///   GET /dream-team?leagueId={id}      -> { dreamTeam: {
///     goalkeeper: [], defenders: [], midfielders: [], forwards: [] } }
/// Each player: { id, firstName, lastName, name, position,
/// positionType, xp, profilePicture }.
/// Only matches with status RESULT_PUBLISHED count, so a league with
/// no published matches returns an empty dream team.
class DreamTeamScreen extends StatefulWidget {
  const DreamTeamScreen({super.key});

  @override
  State<DreamTeamScreen> createState() => _DreamTeamScreenState();
}

class _DreamTeamScreenState extends State<DreamTeamScreen> {
  List<League> _leagues = [];
  String _leagueId = '';
  Map<String, List<Map<String, dynamic>>> _team = const {};
  bool _loading = true;
  String? _error;
  String _positionFilter = 'all';

  static const _filters = [
    ('all', 'All'),
    ('goalkeeper', 'GK'),
    ('defenders', 'DF'),
    ('midfielders', 'MF'),
    ('forwards', 'FW'),
  ];

  @override
  void initState() {
    super.initState();
    _loadLeagues();
  }

  Future<void> _loadLeagues() async {
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/leagues');
      final leagues = _parseLeagues(data);
      if (!mounted) return;
      setState(() => _leagues = leagues);
      if (leagues.isNotEmpty) {
        setState(() => _leagueId = leagues.first.id);
        await _loadDreamTeam();
      } else {
        setState(() => _loading = false);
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

  Future<void> _loadDreamTeam() async {
    if (_leagueId.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/dream-team',
          query: {'leagueId': _leagueId});
      final dreamTeam = data is Map<String, dynamic>
          ? (data['dreamTeam'] as Map<String, dynamic>?)
          : null;
      if (!mounted) return;
      setState(() {
        _team = {
          'goalkeeper': _asMaps(dreamTeam?['goalkeeper']),
          'defenders': _asMaps(dreamTeam?['defenders']),
          'midfielders': _asMaps(dreamTeam?['midfielders']),
          'forwards': _asMaps(dreamTeam?['forwards']),
        };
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

  int get _totalPlayers =>
      _team.values.fold(0, (sum, list) => sum + list.length);

  List<Map<String, dynamic>> _visible(String key) {
    if (_positionFilter == 'all') return _team[key] ?? const [];
    return _positionFilter == key ? (_team[key] ?? const []) : const [];
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadDreamTeam,
      color: AppColors.primary,
      child: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('DREAM TEAM', style: AppText.pageTitle),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'The best XI in your league, picked by total XP per position.',
              style: AppText.dim,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: DropdownButtonFormField<String>(
              value: _leagueId.isEmpty ? null : _leagueId,
              decoration: const InputDecoration(labelText: 'League'),
              items: _leagues
                  .map((l) =>
                      DropdownMenuItem(value: l.id, child: Text(l.name)))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _leagueId = v);
                _loadDreamTeam();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Wrap(
              spacing: 8,
              children: _filters.map((f) {
                final selected = _positionFilter == f.$1;
                return ChoiceChip(
                  label: Text(f.$2),
                  selected: selected,
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surface2,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.textDim,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) =>
                      setState(() => _positionFilter = f.$1),
                );
              }).toList(),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: LoadingView(message: 'Loading dream team...'),
            )
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _loadDreamTeam)
          else if (_totalPlayers == 0)
            const EmptyView(
              message:
                  'No dream team yet — play and publish some matches first!',
              icon: Icons.sports_soccer_outlined,
            )
          else
            _pitch(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _pitch() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
      ),
      child: Stack(
        children: [
          // Centre line and circle, like the pitch markings.
          Positioned.fill(
            child: Column(
              children: [
                const Spacer(),
                Container(height: 1, color: Colors.white.withOpacity(0.35)),
                const Spacer(),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: 0,
            child: Center(
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Colors.white.withOpacity(0.35), width: 1),
                ),
              ),
            ),
          ),
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
            child: Column(
              children: [
                _positionRow('FORWARDS', _visible('forwards')),
                _positionRow('MIDFIELDERS', _visible('midfielders')),
                _positionRow('DEFENDERS', _visible('defenders')),
                _positionRow('GOALKEEPER', _visible('goalkeeper')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _positionRow(String label, List<Map<String, dynamic>> players) {
    if (players.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: players.map(_playerDot).toList(),
          ),
        ],
      ),
    );
  }

  Widget _playerDot(Map<String, dynamic> raw) {
    final user = User.fromJson(raw);
    final name = (raw['name'] ?? '').toString();
    final displayName = name.isNotEmpty
        ? name
        : (user.fullName.isEmpty ? 'Player' : user.fullName);
    final xp = raw['xp'];
    final xpText = xp == null ? '' : '$xp XP';
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, Routes.playerDetail,
          arguments: user.id),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.primary,
              backgroundImage: user.avatarUrl.isNotEmpty &&
                      user.avatarUrl.startsWith('http')
                  ? NetworkImage(user.avatarUrl)
                  : null,
              child: user.avatarUrl.isEmpty
                  ? Text(
                      user.initials,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                shadows: [
                  Shadow(
                      color: Colors.black54,
                      offset: Offset(0, 1),
                      blurRadius: 2),
                ],
              ),
            ),
            if (xpText.isNotEmpty)
              Text(
                xpText,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.gold,
                  shadows: [
                    Shadow(
                        color: Colors.black54,
                        offset: Offset(0, 1),
                        blurRadius: 2),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
