import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Join League — mirrors the website's join flow. The website's
/// /join-league page itself only forwards an invite code to /home,
/// where the join happens via leagueAPI.joinLeague:
///   POST /leagues/join  { inviteCode }  -> { league } (or an error)
/// This screen lets the user type an invite code, or pick a league
/// from the list (POST /leagues/{id}/join). On success it navigates
/// to the league.
class JoinLeagueScreen extends StatefulWidget {
  const JoinLeagueScreen({super.key});

  @override
  State<JoinLeagueScreen> createState() => _JoinLeagueScreenState();
}

class _JoinLeagueScreenState extends State<JoinLeagueScreen> {
  final _codeController = TextEditingController();
  List<League> _leagues = [];
  bool _loadingLeagues = true;
  String? _leaguesError;
  bool _joining = false;
  String? _joiningLeagueId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLeagues();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadLeagues() async {
    setState(() {
      _loadingLeagues = true;
      _leaguesError = null;
    });
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/leagues');
      final leagues = _parseLeagues(data);
      if (!mounted) return;
      setState(() {
        _leagues = leagues;
        _loadingLeagues = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _leaguesError = e.message;
        _loadingLeagues = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _leaguesError = e.toString();
        _loadingLeagues = false;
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

  String? _leagueIdFrom(dynamic data) {
    if (data is Map<String, dynamic>) {
      final league = data['league'];
      if (league is Map) {
        final id = (league['id'] ?? league['_id'])?.toString();
        if (id != null && id.isNotEmpty) return id;
      }
      final id = (data['id'] ?? data['_id'])?.toString();
      if (id != null && id.isNotEmpty) return id;
      final leagueId = data['leagueId']?.toString();
      if (leagueId != null && leagueId.isNotEmpty) return leagueId;
    }
    return null;
  }

  Future<void> _joinByCode() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _error = 'Please enter an invite code');
      return;
    }
    setState(() {
      _joining = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final data = await api.post('/leagues/join', body: {'inviteCode': code});
      final leagueId = _leagueIdFrom(data);
      if (!mounted) return;
      setState(() => _joining = false);
      if (leagueId != null) {
        Navigator.pushReplacementNamed(context, Routes.leagueDetail,
            arguments: leagueId);
      } else if (data is Map<String, dynamic> &&
          data['success'] == false) {
        setState(() => _error = (data['message'] ?? 'Failed to join league')
            .toString());
      } else {
        setState(() => _error = 'Joined, but the league could not be opened');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _joinById(League league) async {
    setState(() {
      _joiningLeagueId = league.id;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      await api.post('/leagues/${league.id}/join');
      if (!mounted) return;
      setState(() => _joiningLeagueId = null);
      Navigator.pushReplacementNamed(context, Routes.leagueDetail,
          arguments: league.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _joiningLeagueId = null;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _joiningLeagueId = null;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadLeagues,
      color: AppColors.primary,
      child: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('JOIN LEAGUE', style: AppText.pageTitle),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Enter the invite code shared by your league admin.',
              style: AppText.dim,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: TextField(
              controller: _codeController,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Invite code',
                hintText: 'e.g. ABCD1234',
                prefixIcon:
                    Icon(Icons.mail_outline, color: AppColors.textMuted),
              ),
              onSubmitted: (_) => _joinByCode(),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(_error!,
                  style: const TextStyle(color: AppColors.error)),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: ElevatedButton(
              onPressed: _joining ? null : _joinByCode,
              child: _joining
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('JOIN LEAGUE'),
            ),
          ),
          const SectionHeader(title: 'Or pick a league'),
          if (_loadingLeagues)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: LoadingView(message: 'Loading leagues...'),
            )
          else if (_leaguesError != null)
            ErrorView(message: _leaguesError!, onRetry: _loadLeagues)
          else if (_leagues.isEmpty)
            const EmptyView(
                message: 'No leagues available right now',
                icon: Icons.shield_outlined)
          else
            ..._leagues.map((league) {
              final memberCount = league.memberCount > 0
                  ? league.memberCount
                  : league.members.length;
              final joining = _joiningLeagueId == league.id;
              return CfCard(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        league.name.isNotEmpty
                            ? league.name[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(league.name, style: AppText.cardTitle),
                          Text(
                            '$memberCount ${memberCount == 1 ? 'Member' : 'Members'}',
                            style: AppText.smallDim,
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed:
                          joining ? null : () => _joinById(league),
                      child: joining
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('JOIN'),
                    ),
                  ],
                ),
              );
            }),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
