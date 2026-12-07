import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Edit Match — mirrors the website's Edit Match page
/// (src/app/league/[id]/match/[matchId]/edit/_components/
/// EditMatchPage.tsx): select home/away players, captain pickers,
/// availability toggles, save.
///
/// Endpoints (verified against ChampionFootballer-server):
///   GET  /matches/{id}                       -> match (leagueId,
///     homeTeamName, awayTeamName, date, location, goals, status)
///   GET  /leagues/{id}                       -> league members
///   GET  /leagues/{lid}/matches/{mid}        -> detailed match
///     (homeTeamUsers[], awayTeamUsers[], captains)
///   GET  /matches/{id}/availability          -> availability list
///   POST /matches/{id}/availability          { available }
///   PUT  /matches/{id}                       { date, status,
///     homeTeamGoals, awayTeamGoals }  (admin only)
///   POST /leagues/{lid}/matches/{mid}/make-captain { team, userId }
///   POST /leagues/{lid}/matches/{mid}/switch       { userId, from }
///   POST /leagues/{lid}/matches/{mid}/remove       { team, userId }
///
/// The website saves team names, location and brand-new roster
/// additions with PATCH /leagues/{id}/matches/{matchId} (multipart
/// FormData). The provided ApiClient has no PATCH or multipart
/// support, so those three fields are shown read-only here and the
/// save below uses only the calls above; see the report for details.
class EditMatchScreen extends StatefulWidget {
  const EditMatchScreen({super.key, required this.matchId});

  final String matchId;

  @override
  State<EditMatchScreen> createState() => _EditMatchScreenState();
}

class _EditMatchScreenState extends State<EditMatchScreen> {
  Map<String, dynamic>? _match;
  String _leagueId = '';
  List<User> _members = [];
  Set<String> _homeIds = {};
  Set<String> _awayIds = {};
  Set<String> _origHomeIds = {};
  Set<String> _origAwayIds = {};
  String? _homeCaptainId;
  String? _awayCaptainId;
  String? _origHomeCaptainId;
  String? _origAwayCaptainId;
  DateTime? _date;
  String _status = 'SCHEDULED';
  int _homeGoals = 0;
  int _awayGoals = 0;
  Map<String, String> _availability = {};
  bool? _myAvailable;
  bool _loading = true;
  String? _error;
  bool _saving = false;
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
      final matchData = await api.get('/matches/${widget.matchId}');
      final matchMap = matchData is Map<String, dynamic>
          ? (matchData['match'] as Map<String, dynamic>?)
          : null;
      if (matchMap == null) throw ApiException('Match not found');
      final leagueId = (matchMap['leagueId'] ?? '').toString();

      final results = await Future.wait([
        if (leagueId.isNotEmpty) api.get('/leagues/$leagueId'),
        if (leagueId.isNotEmpty)
          api
              .get('/leagues/$leagueId/matches/${widget.matchId}')
              .catchError((_) => null),
        api
            .get('/matches/${widget.matchId}/availability')
            .catchError((_) => null),
      ]);
      Map<String, dynamic>? leagueMap;
      Map<String, dynamic>? detailMap;
      dynamic availabilityData;
      var idx = 0;
      if (leagueId.isNotEmpty) {
        leagueMap = results[idx++] is Map<String, dynamic>
            ? (results[idx - 1] as Map<String, dynamic>)['league']
                as Map<String, dynamic>?
            : null;
        final detailRaw = results[idx++];
        detailMap = detailRaw is Map<String, dynamic>
            ? (detailRaw['match'] as Map<String, dynamic>?) ?? detailRaw
            : null;
      }
      availabilityData = results[idx];

      final detail = detailMap ?? matchMap;
      final homeUsers = _asMaps(detail['homeTeamUsers']);
      final awayUsers = _asMaps(detail['awayTeamUsers']);
      final homeIds =
          homeUsers.map((u) => (u['id'] ?? u['_id'] ?? '').toString()).toSet();
      final awayIds =
          awayUsers.map((u) => (u['id'] ?? u['_id'] ?? '').toString()).toSet();
      homeIds.remove('');
      awayIds.remove('');

      final members = leagueMap == null
          ? <User>[]
          : _asMaps(leagueMap['members'])
              .map((m) => User.fromJson(m))
              .toList();
      // Make sure rostered players are in the member list too.
      final knownIds = members.map((m) => m.id).toSet();
      for (final u in [...homeUsers, ...awayUsers]) {
        final user = User.fromJson(u);
        if (user.id.isNotEmpty && !knownIds.contains(user.id)) {
          members.add(user);
          knownIds.add(user.id);
        }
      }

      String? captainId(dynamic v) {
        if (v is Map) {
          return (v['id'] ?? v['_id'] ?? v['userId'])?.toString();
        }
        final s = (v ?? '').toString();
        return s.isEmpty ? null : s;
      }

      final availability = <String, String>{};
      final availList = availabilityData is Map<String, dynamic>
          ? _asMaps(availabilityData['availability'] ??
              availabilityData['users'])
          : _asMaps(availabilityData);
      for (final a in availList) {
        final uid = (a['userId'] ?? a['user_id'] ?? a['id'] ?? '').toString();
        final status = (a['status'] ?? '').toString();
        if (uid.isNotEmpty && status.isNotEmpty) availability[uid] = status;
      }

      if (!mounted) return;
      setState(() {
        _match = matchMap;
        _leagueId = leagueId;
        _members = members;
        _homeIds = homeIds;
        _awayIds = awayIds;
        _origHomeIds = Set.of(homeIds);
        _origAwayIds = Set.of(awayIds);
        _homeCaptainId = captainId(detail['homeCaptainId'] ??
            detail['homeCaptain'] ??
            matchMap['homeCaptainId']);
        _awayCaptainId = captainId(detail['awayCaptainId'] ??
            detail['awayCaptain'] ??
            matchMap['awayCaptainId']);
        _origHomeCaptainId = _homeCaptainId;
        _origAwayCaptainId = _awayCaptainId;
        _date = DateTime.tryParse((matchMap['date'] ?? '').toString());
        _status = (matchMap['status'] ?? 'SCHEDULED').toString();
        _homeGoals = _asInt(matchMap['homeTeamGoals']);
        _awayGoals = _asInt(matchMap['awayTeamGoals']);
        _availability = availability;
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

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.surface2,
      ),
    );
  }

  void _togglePlayer(String userId, bool isHome, bool selected) {
    setState(() {
      if (selected) {
        if (isHome) {
          _homeIds.add(userId);
          _awayIds.remove(userId);
        } else {
          _awayIds.add(userId);
          _homeIds.remove(userId);
        }
      } else {
        if (isHome) {
          _homeIds.remove(userId);
        } else {
          _awayIds.remove(userId);
        }
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _setMyAvailability(bool available) async {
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
      _showMessage(available
          ? 'You are marked available'
          : 'You are marked unavailable');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _savingAvailability = false);
      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingAvailability = false);
      _showMessage(e.toString(), isError: true);
    }
  }

  Future<void> _save() async {
    if (_leagueId.isEmpty) {
      _showMessage('League not found for this match', isError: true);
      return;
    }
    setState(() => _saving = true);
    final api = context.read<ApiClient>();
    final skippedAdds = <String>[];
    try {
      // 1. Match fields: date, status and score.
      await api.put('/matches/${widget.matchId}', body: {
        if (_date != null) 'date': _date!.toIso8601String(),
        'status': _status,
        'homeTeamGoals': _homeGoals,
        'awayTeamGoals': _awayGoals,
      });

      // 2. Captains (only the sides that changed).
      if (_homeCaptainId != _origHomeCaptainId &&
          _homeCaptainId != null) {
        await api.post(
            '/leagues/$_leagueId/matches/${widget.matchId}/make-captain',
            body: {'team': 'home', 'userId': _homeCaptainId});
      }
      if (_awayCaptainId != _origAwayCaptainId &&
          _awayCaptainId != null) {
        await api.post(
            '/leagues/$_leagueId/matches/${widget.matchId}/make-captain',
            body: {'team': 'away', 'userId': _awayCaptainId});
      }

      // 3. Roster changes: moved players switch teams, removed
      //    players are taken off the team.
      for (final id in _origHomeIds.difference(_homeIds)) {
        if (_awayIds.contains(id)) {
          await api.post(
              '/leagues/$_leagueId/matches/${widget.matchId}/switch',
              body: {'userId': id, 'from': 'home'});
        } else {
          await api.post(
              '/leagues/$_leagueId/matches/${widget.matchId}/remove',
              body: {'team': 'home', 'userId': id});
        }
      }
      for (final id in _origAwayIds.difference(_awayIds)) {
        if (_homeIds.contains(id)) {
          await api.post(
              '/leagues/$_leagueId/matches/${widget.matchId}/switch',
              body: {'userId': id, 'from': 'away'});
        } else {
          await api.post(
              '/leagues/$_leagueId/matches/${widget.matchId}/remove',
              body: {'team': 'away', 'userId': id});
        }
      }
      // Brand-new additions (a league member in neither original
      // team) can only be saved with the web's PATCH endpoint,
      // which the ApiClient cannot call — report them instead of
      // silently dropping them.
      for (final id in _homeIds.difference(_origHomeIds)
          .difference(_origAwayIds)) {
        skippedAdds.add(id);
      }
      for (final id in _awayIds.difference(_origAwayIds)
          .difference(_origHomeIds)) {
        skippedAdds.add(id);
      }

      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(skippedAdds.isEmpty
          ? 'Match updated'
          : 'Match updated, but ${skippedAdds.length} new player(s) could not be added — the server needs the PATCH endpoint for that');
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _match;
    return Scaffold(
      appBar: AppBar(title: const Text('EDIT MATCH')),
      body: _loading
          ? const LoadingView(message: 'Loading match...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : match == null
                  ? const EmptyView(message: 'Match not found')
                  : ListView(
                      children: [
                        _infoCard(match),
                        _teamCard(
                          title: (match['homeTeamName'] ?? 'HOME').toString(),
                          color: AppColors.primary,
                          isHome: true,
                          captainId: _homeCaptainId,
                          onCaptainChanged: (v) =>
                              setState(() => _homeCaptainId = v),
                        ),
                        _teamCard(
                          title: (match['awayTeamName'] ?? 'AWAY').toString(),
                          color: AppColors.away,
                          isHome: false,
                          captainId: _awayCaptainId,
                          onCaptainChanged: (v) =>
                              setState(() => _awayCaptainId = v),
                        ),
                        _availabilityCard(),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: ElevatedButton(
                            onPressed: _saving ? null : _save,
                            child: _saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white),
                                  )
                                : const Text('SAVE MATCH'),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
    );
  }

  Widget _infoCard(Map<String, dynamic> match) {
    final location = (match['location'] ?? '').toString();
    return CfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${(match['homeTeamName'] ?? 'Home')}  vs  ${(match['awayTeamName'] ?? 'Away')}',
                  style: AppText.cardTitle,
                ),
              ),
            ],
          ),
          if (location.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(location, style: AppText.smallDim),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_date == null
                      ? 'Pick a date'
                      : DateFormat('d MMM yyyy').format(_date!)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(
                        value: 'SCHEDULED', child: Text('Scheduled')),
                    DropdownMenuItem(
                        value: 'RESULT_PUBLISHED',
                        child: Text('Result published')),
                    DropdownMenuItem(
                        value: 'cancelled', child: Text('Cancelled')),
                  ],
                  onChanged: (v) =>
                      setState(() => _status = v ?? 'SCHEDULED'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _scoreField('Home goals', _homeGoals,
                    (v) => setState(() => _homeGoals = v)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _scoreField('Away goals', _awayGoals,
                    (v) => setState(() => _awayGoals = v)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scoreField(
      String label, int value, ValueChanged<int> onChanged) {
    return TextFormField(
      initialValue: '$value',
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
      onChanged: (text) {
        final v = int.tryParse(text);
        if (v != null && v >= 0) onChanged(v);
      },
    );
  }

  Widget _teamCard({
    required String title,
    required Color color,
    required bool isHome,
    required String? captainId,
    required ValueChanged<String?> onCaptainChanged,
  }) {
    final selectedIds = isHome ? _homeIds : _awayIds;
    final teamPlayers =
        _members.where((m) => selectedIds.contains(m.id)).toList();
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
              Expanded(
                child: Text(title.toUpperCase(), style: AppText.sectionTitle),
              ),
              Text('${selectedIds.length} selected',
                  style: AppText.smallDim),
            ],
          ),
          const SizedBox(height: 12),
          // Captain picker. Flutter's DropdownButtonFormField centres
          // its trailing chevron vertically by default — do not add
          // custom icon alignment overrides (the website had this
          // chevron bug from a custom endAdornment override).
          DropdownButtonFormField<String>(
            value: teamPlayers.any((p) => p.id == captainId)
                ? captainId
                : null,
            decoration: const InputDecoration(labelText: 'Captain'),
            hint: const Text('Select captain'),
            items: teamPlayers
                .map((p) => DropdownMenuItem(
                    value: p.id,
                    child: Text(
                        p.fullName.isEmpty ? 'Player' : p.fullName)))
                .toList(),
            onChanged: onCaptainChanged,
          ),
          const SizedBox(height: 8),
          if (_members.isEmpty)
            const Text('No league members found', style: AppText.dim)
          else
            ..._members.map((member) {
              final inThisTeam = selectedIds.contains(member.id);
              final inOtherTeam =
                  (isHome ? _awayIds : _homeIds).contains(member.id);
              final status = _availability[member.id];
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Row(
                  children: [
                    Avatar(
                        name: member.fullName,
                        imageUrl: member.avatarUrl,
                        radius: 16),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          member.fullName.isEmpty
                              ? 'Player'
                              : member.fullName,
                          style: AppText.cardTitle),
                    ),
                    if (status != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: status.toLowerCase() == 'available'
                              ? AppColors.success
                              : AppColors.error,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          status.toLowerCase() == 'available'
                              ? 'AVAILABLE'
                              : 'UNAVAILABLE',
                          style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white),
                        ),
                      ),
                  ],
                ),
                subtitle: inOtherTeam
                    ? Text(
                        'In ${isHome ? 'away' : 'home'} team — tap to move',
                        style: AppText.smallDim,
                      )
                    : null,
                value: inThisTeam,
                onChanged: (v) =>
                    _togglePlayer(member.id, isHome, v ?? false),
              );
            }),
        ],
      ),
    );
  }

  Widget _availabilityCard() {
    return CfCard(
      child: Row(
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
                ButtonSegment(value: true, label: Text('Available')),
                ButtonSegment(value: false, label: Text('Unavailable')),
              ],
              selected: _myAvailable == null ? {} : {_myAvailable!},
              onSelectionChanged: (s) => _setMyAvailability(s.first),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return AppColors.primary;
                  }
                  return AppColors.surface2;
                }),
                foregroundColor: WidgetStateProperty.all(AppColors.text),
              ),
            ),
        ],
      ),
    );
  }
}
