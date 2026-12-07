import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// All Leagues — mirrors the website's /all-leagues page:
/// list of leagues from GET /leagues, a search field, each row shows
/// the league name, season and member count. Tap opens the league.
/// "Create League" posts to POST /leagues (web leagueAPI.createLeague,
/// CreateLeagueDTO: { name, description?, startDate? }).
class AllLeaguesScreen extends StatefulWidget {
  const AllLeaguesScreen({super.key});

  @override
  State<AllLeaguesScreen> createState() => _AllLeaguesScreenState();
}

class _AllLeaguesScreenState extends State<AllLeaguesScreen> {
  List<League> _leagues = [];
  List<League> _filtered = [];
  bool _loading = true;
  String? _error;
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

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/leagues');
      final leagues = _parseLeagues(data);
      if (!mounted) return;
      setState(() {
        _leagues = leagues;
        _applyFilter();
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

  void _applyFilter() {
    final q = _searchController.text.trim().toLowerCase();
    _filtered = q.isEmpty
        ? List.of(_leagues)
        : _leagues.where((l) => l.name.toLowerCase().contains(q)).toList();
  }

  void _openCreateLeague() {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final maxGamesController = TextEditingController();
    var saving = false;
    String? formError;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text('CREATE LEAGUE', style: AppText.sectionTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'League name',
                  hintText: 'e.g. Sunday League',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: maxGamesController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Max games (optional)',
                  hintText: 'e.g. 10',
                ),
              ),
              if (formError != null) ...[
                const SizedBox(height: 12),
                Text(formError!, style: const TextStyle(color: AppColors.error)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) {
                        setDialogState(
                            () => formError = 'League name is required');
                        return;
                      }
                      final maxGames =
                          int.tryParse(maxGamesController.text.trim());
                      setDialogState(() {
                        saving = true;
                        formError = null;
                      });
                      final api = context.read<ApiClient>();
                      try {
                        final data = await api.post('/leagues', body: {
                          'name': name,
                          if (descriptionController.text.trim().isNotEmpty)
                            'description': descriptionController.text.trim(),
                          if (maxGames != null) 'maxGames': maxGames,
                        });
                        final map = data as Map<String, dynamic>?;
                        final leagueMap = map?['league'];
                        final newId = leagueMap is Map
                            ? (leagueMap['id'] ?? leagueMap['_id'])
                                ?.toString()
                            : map?['id']?.toString();
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        await _load();
                        if (!mounted) return;
                        if (newId != null && newId.isNotEmpty) {
                          Navigator.pushNamed(
                              context, Routes.leagueDetail,
                              arguments: newId);
                        }
                      } on ApiException catch (e) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          saving = false;
                          formError = e.message;
                        });
                      } catch (e) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          saving = false;
                          formError = e.toString();
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('CREATE'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text('ALL LEAGUES', style: AppText.pageTitle),
                ),
                ElevatedButton.icon(
                  onPressed: _openCreateLeague,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('CREATE LEAGUE'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(_applyFilter),
              decoration: const InputDecoration(
                hintText: 'Search leagues...',
                prefixIcon: Icon(Icons.search, color: AppColors.textMuted),
              ),
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: LoadingView(message: 'Loading leagues...'),
            )
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else if (_filtered.isEmpty)
            const EmptyView(
              message: 'No leagues found. Create one to get started!',
              icon: Icons.shield_outlined,
            )
          else
            ..._filtered.map(_leagueTile),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _leagueTile(League league) {
    final memberCount =
        league.memberCount > 0 ? league.memberCount : league.members.length;
    return CfCard(
      onTap: () => Navigator.pushNamed(context, Routes.leagueDetail,
          arguments: league.id),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.primary,
            child: Text(
              league.name.isNotEmpty ? league.name[0].toUpperCase() : '?',
              style: const TextStyle(
                  fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(league.name, style: AppText.cardTitle),
                const SizedBox(height: 2),
                Text(
                  [
                    if (league.season.isNotEmpty) league.season,
                    if (league.year != null) '${league.year}',
                    '$memberCount ${memberCount == 1 ? 'Member' : 'Members'}',
                  ].join('  •  '),
                  style: AppText.smallDim,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right,
              color: AppColors.textMuted, size: 20),
        ],
      ),
    );
  }
}
