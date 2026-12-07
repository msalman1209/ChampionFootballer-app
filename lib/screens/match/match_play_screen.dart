import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Match Play — live match scoring UI.
///
/// NOTE: the website's play page
/// (src/app/league/[id]/match/[matchId]/play/_components/page.tsx)
/// is currently a stub — the whole implementation is commented out
/// and the live component only renders a heading. This screen is
/// built from that page's intended endpoints, verified against
/// ChampionFootballer-server (src/routes/matches.ts):
///   GET  /matches/{id}               -> match + lineups
///   GET  /matches/{id}/stats         -> submitted player stats
///   GET  /matches/{id}/votes         -> { votes, userVote } (MOTM)
///   POST /matches/{id}/votes         { votedForId } (null to clear)
///   POST /matches/{id}/stats         { playerId, goals, assists,
///     cleanSheets, yellowCards, redCards, minutesPlayed }
///   POST /matches/{id}/confirm       -> confirm the result
/// The commented web code saved the score with
/// POST /matches/{id}/upload-result, but that endpoint does NOT
/// exist in the backend, so the score is saved with
/// PUT /matches/{id} { homeTeamGoals, awayTeamGoals }
/// (backend: admin only, and it validates the score against the
/// submitted player stats).
class MatchPlayScreen extends StatefulWidget {
  const MatchPlayScreen({super.key, required this.matchId});

  final String matchId;

  @override
  State<MatchPlayScreen> createState() => _MatchPlayScreenState();
}

class _MatchPlayScreenState extends State<MatchPlayScreen> {
  Map<String, dynamic>? _match;
  List<Map<String, dynamic>> _stats = [];
  Map<String, dynamic> _votes = {};
  String? _userVote;
  bool _loading = true;
  String? _error;

  int _homeGoals = 0;
  int _awayGoals = 0;
  bool _savingScore = false;
  bool _confirming = false;

  String? _statsPlayerId;
  final _goalsController = TextEditingController(text: '0');
  final _assistsController = TextEditingController(text: '0');
  final _cleanSheetsController = TextEditingController(text: '0');
  final _yellowController = TextEditingController(text: '0');
  final _redController = TextEditingController(text: '0');
  final _minutesController = TextEditingController(text: '0');
  bool _savingStats = false;
  String? _statsError;
  String? _votingPlayerId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _goalsController.dispose();
    _assistsController.dispose();
    _cleanSheetsController.dispose();
    _yellowController.dispose();
    _redController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  List<User> get _lineup {
    final users = <User>[];
    for (final raw in [
      ..._asMaps(_match?['homeTeamUsers']),
      ..._asMaps(_match?['awayTeamUsers']),
    ]) {
      users.add(User.fromJson(raw));
    }
    return users;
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
      ]);
      final matchData = results[0];
      final matchMap = matchData is Map<String, dynamic>
          ? (matchData['match'] as Map<String, dynamic>?)
          : null;
      if (matchMap == null) throw ApiException('Match not found');
      if (!mounted) return;
      setState(() {
        _match = matchMap;
        _homeGoals = _asInt(matchMap['homeTeamGoals']);
        _awayGoals = _asInt(matchMap['awayTeamGoals']);
        _stats = results[1] is Map<String, dynamic>
            ? _asMaps((results[1] as Map<String, dynamic>)['stats'])
            : const [];
        _votes = results[2] is Map<String, dynamic>
            ? _asStringMap((results[2] as Map<String, dynamic>)['votes'])
            : const {};
        _userVote = results[2] is Map<String, dynamic>
            ? ((results[2] as Map<String, dynamic>)['userVote'] ??
                    (results[2] as Map<String, dynamic>)['votedForId'])
                ?.toString()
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

  static int _asInt(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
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

  int _votesFor(String userId) {
    final v = _votes[userId];
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.surface2,
      ),
    );
  }

  Future<void> _saveScore() async {
    setState(() => _savingScore = true);
    final api = context.read<ApiClient>();
    try {
      await api.put('/matches/${widget.matchId}', body: {
        'homeTeamGoals': _homeGoals,
        'awayTeamGoals': _awayGoals,
      });
      if (!mounted) return;
      setState(() => _savingScore = false);
      _showMessage('Result saved: $_homeGoals - $_awayGoals');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _savingScore = false);
      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingScore = false);
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _confirmResult() async {
    setState(() => _confirming = true);
    final api = context.read<ApiClient>();
    try {
      await api.post('/matches/${widget.matchId}/confirm');
      if (!mounted) return;
      setState(() => _confirming = false);
      _showMessage('Result confirmed');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _confirming = false);
      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _confirming = false);
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _submitStats() async {
    final playerId = _statsPlayerId ??
        context.read<AuthService>().user?.id ??
        '';
    if (playerId.isEmpty) {
      setState(() => _statsError = 'Pick a player first');
      return;
    }
    setState(() {
      _savingStats = true;
      _statsError = null;
    });
    final api = context.read<ApiClient>();
    try {
      await api.post('/matches/${widget.matchId}/stats', body: {
        'playerId': playerId,
        'goals': _asInt(_goalsController.text),
        'assists': _asInt(_assistsController.text),
        'cleanSheets': _asInt(_cleanSheetsController.text),
        'yellowCards': _asInt(_yellowController.text),
        'redCards': _asInt(_redController.text),
        'minutesPlayed': _asInt(_minutesController.text),
      });
      if (!mounted) return;
      setState(() => _savingStats = false);
      _showMessage('Stats submitted');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _savingStats = false;
        _statsError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _savingStats = false;
        _statsError = e.toString();
      });
    }
  }

  Future<void> _vote(String playerId) async {
    setState(() => _votingPlayerId = playerId);
    final api = context.read<ApiClient>();
    try {
      final data = await api.post('/matches/${widget.matchId}/votes',
          body: {
            'votedForId': _userVote == playerId ? null : playerId,
          });
      if (!mounted) return;
      setState(() {
        _votingPlayerId = null;
        if (data is Map<String, dynamic>) {
          _votes = _asStringMap(data['votes']);
          _userVote = (data['userVote'] ?? data['votedForId'])?.toString();
        }
      });
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _votingPlayerId = null);
      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _votingPlayerId = null);
      _showMessage(e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _match;
    return Scaffold(
      appBar: AppBar(title: const Text('PLAY MATCH')),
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
                          _scoreCard(match),
                          const SectionHeader(title: 'My Stats'),
                          _statsForm(),
                          const SectionHeader(title: 'Man of the Match'),
                          _motmList(),
                          const SectionHeader(title: 'Submitted Stats'),
                          _statsTable(),
                          const SizedBox(height: 24),
                        ],
                      ),
      ),
    );
  }

  Widget _scoreCard(Map<String, dynamic> match) {
    final home = (match['homeTeamName'] ?? 'Home').toString();
    final away = (match['awayTeamName'] ?? 'Away').toString();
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
          Row(
            children: [
              Expanded(
                  child: Text(home,
                      textAlign: TextAlign.center,
                      style: AppText.cardTitle)),
              const SizedBox(width: 8),
              _goalStepper(_homeGoals, (v) {
                setState(() => _homeGoals = v);
              }),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('-',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.text)),
              ),
              _goalStepper(_awayGoals, (v) {
                setState(() => _awayGoals = v);
              }),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(away,
                      textAlign: TextAlign.center,
                      style: AppText.cardTitle)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _savingScore ? null : _saveScore,
                  child: _savingScore
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('SAVE RESULT'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: _confirming ? null : _confirmResult,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.success),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _confirming
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.primary),
                        )
                      : const Text('CONFIRM RESULT'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _goalStepper(int value, ValueChanged<int> onChanged) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 18),
            onPressed:
                value > 0 ? () => onChanged(value - 1) : null,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 18),
            onPressed: () => onChanged(value + 1),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
    );
  }

  Widget _statsForm() {
    final me = context.watch<AuthService>().user;
    final players = _lineup;
    final selectedId = _statsPlayerId ?? me?.id ?? '';
    return CfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            value: players.any((p) => p.id == selectedId) ? selectedId : null,
            decoration: const InputDecoration(labelText: 'Player'),
            items: players
                .map((p) => DropdownMenuItem(
                    value: p.id,
                    child: Text(p.fullName.isEmpty ? 'Player' : p.fullName)))
                .toList(),
            onChanged: (v) => setState(() => _statsPlayerId = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _numberField('Goals', _goalsController),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField('Assists', _assistsController),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField('Clean sheets', _cleanSheetsController),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _numberField('Yellow cards', _yellowController),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField('Red cards', _redController),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField('Minutes', _minutesController),
              ),
            ],
          ),
          if (_statsError != null) ...[
            const SizedBox(height: 8),
            Text(_statsError!,
                style: const TextStyle(color: AppColors.error)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _savingStats ? null : _submitStats,
              child: _savingStats
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('SUBMIT STATS'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _numberField(String label, TextEditingController controller) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _motmList() {
    final players = _lineup;
    if (players.isEmpty) {
      return const EmptyView(
          message: 'No players in this match yet',
          icon: Icons.group_outlined);
    }
    return Column(
      children: players.map((p) {
        final votes = _votesFor(p.id);
        final voted = _userVote == p.id;
        final voting = _votingPlayerId == p.id;
        return CfCard(
          onTap: voting ? null : () => _vote(p.id),
          child: Row(
            children: [
              Avatar(name: p.fullName, imageUrl: p.avatarUrl, radius: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(p.fullName.isEmpty ? 'Player' : p.fullName,
                    style: AppText.cardTitle),
              ),
              if (voting)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.primary),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      voted ? Icons.how_to_vote : Icons.how_to_vote_outlined,
                      color: voted ? AppColors.gold : AppColors.textMuted,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text('$votes', style: AppText.cardTitle),
                  ],
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _statsTable() {
    if (_stats.isEmpty) {
      return const EmptyView(
          message: 'No stats submitted yet',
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
            final userMap = s['user'] is Map
                ? Map<String, dynamic>.from(s['user'] as Map)
                : null;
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
          SizedBox(
              width: 36,
              child: Text(goals, textAlign: TextAlign.center, style: style)),
          SizedBox(
              width: 36,
              child:
                  Text(assists, textAlign: TextAlign.center, style: style)),
          SizedBox(
              width: 36,
              child: Text(cleanSheets,
                  textAlign: TextAlign.center, style: style)),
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
}
