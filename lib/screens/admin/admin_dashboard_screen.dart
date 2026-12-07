import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Admin Dashboard — mirrors the website
/// (web: src/app/admin/dashboard/page.tsx).
///
/// Sections (website sidebar):
///   DATABASE MANAGEMENT: Leagues, Seasons & Matches (db_explorer)
///   STATIC CONTENT & CMS PAGES: Rewards & Badges, Main Landing, Home,
///   Footer & Social, All Leagues Banner, All Matches Banner, All
///   Players, Player Stats, Player Career, Trophy Room, Profile,
///   App Info & Legal, All CMS Pages Overview
///
/// Endpoints (admin token = the signed-in admin's JWT):
///   GET    /api/admin/static-content            -> { success, items: [...] }
///   PATCH  /api/admin/static-content/{key}      (edit)
///   POST   /api/admin/static-content            (new item)
///   DELETE /api/admin/static-content/{key}
///   GET    /leagues (fallback /api/leagues)
///   GET    /leagues/{id}/seasons (fallback /api/leagues/{id}/seasons)
///   GET    /leagues/{id}/matches?all=1&seasonId= (fallback /api/...)
/// A 401/403 anywhere sends the user back to the admin login.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _CmsItem {
  _CmsItem({
    required this.key,
    this.title = '',
    this.content = '',
    this.category = '',
  });

  factory _CmsItem.fromJson(Map<String, dynamic> m) {
    return _CmsItem(
      key: (m['key'] ?? m['id'] ?? '').toString(),
      title: (m['title'] ?? '').toString(),
      content: (m['content'] ?? '').toString(),
      category: (m['category'] ?? '').toString(),
    );
  }

  final String key;
  final String title;
  final String content;
  final String category;
}

class _Section {
  const _Section(this.id, this.label, this.description);

  final String id;
  final String label;
  final String description;
}

const List<_Section> _kSections = [
  _Section('db_explorer', 'Leagues, Seasons & Matches',
      'Explore all database leagues, view season details, and browse matches'),
  _Section('rewards', 'Rewards & Badges Page',
      'Manage all 9 reward rules, XP multipliers, and badge descriptions'),
  _Section('landing', 'Main Landing Page',
      'Manage main landing page hero banners, cards, images, and headlines'),
  _Section('home', 'Home Page & Banners',
      'Manage welcome texts, subtitles, and home highlights'),
  _Section('footer', 'Footer & Social Media',
      'Manage footer social media icons, URLs, and platform links'),
  _Section('leagues', 'All Leagues Banner',
      'Manage All Leagues and League Details info banners'),
  _Section('matches', 'All Matches Banner', 'Manage All Matches info banner'),
  _Section('players', 'All Players Page',
      'Manage All Players main heading, search input, filters, and info banner'),
  _Section('player_stats', 'Player Stats Page',
      'Manage Player Stats page main heading and filters'),
  _Section('career', 'Player Career Page',
      'Manage Player Career History page heading'),
  _Section('trophy', 'Trophy Room Page',
      'Manage Trophy Room page main heading, section titles, and info banner'),
  _Section('profile', 'Profile Page Icons',
      'Manage My Profile info banner and skill icons'),
  _Section('rules', 'App Info & Legal Pages',
      'Manage About CF, How to Play, Contact Us, Terms & Conditions, and Privacy Policy'),
  _Section('all', 'All CMS Pages Overview',
      'View all static content items across the entire platform'),
];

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

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _checkingAdmin = true;
  bool _loading = true;
  String? _error;
  String _tab = 'db_explorer';

  List<_CmsItem> _items = const [];
  List<League> _dbLeagues = const [];
  bool _loadingDb = false;
  String? _dbLeagueId;
  List<_Season> _dbSeasons = const [];
  bool _loadingSeasons = false;
  String? _dbSeasonId;
  List<Match> _dbMatches = const [];
  bool _loadingMatches = false;

  @override
  void initState() {
    super.initState();
    _guardAndLoad();
  }

  Future<void> _guardAndLoad() async {
    final api = context.read<ApiClient>();
    final auth = context.read<AuthService>();
    try {
      final data = await api.get('/auth/status');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final user = map['user'] is Map
          ? Map<String, dynamic>.from(map['user'] as Map)
          : <String, dynamic>{};
      final role = (user['role'] ?? auth.user?.role ?? '').toString();
      final isAdmin = user['isAdmin'] == true ||
          role == 'ADMIN' ||
          role == 'SUPER_ADMIN';
      if (!mounted) return;
      if (!isAdmin) {
        Navigator.pushReplacementNamed(context, Routes.adminLogin);
        return;
      }
      setState(() => _checkingAdmin = false);
      await _loadItems();
      await _loadDbLeagues();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401 || e.statusCode == 403) {
        Navigator.pushReplacementNamed(context, Routes.adminLogin);
        return;
      }
      setState(() {
        _checkingAdmin = false;
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingAdmin = false;
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _goToAdminLogin() {
    if (mounted) {
      Navigator.pushReplacementNamed(context, Routes.adminLogin);
    }
  }

  bool _isAuthError(Object e) =>
      e is ApiException && (e.statusCode == 401 || e.statusCode == 403);

  // ---------------------------------------------------------- CMS items ---

  Future<void> _loadItems() async {
    final api = context.read<ApiClient>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await api.get('/api/admin/static-content');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final raw = map['items'];
      final items = <_CmsItem>[];
      if (raw is List) {
        for (final entry in raw) {
          if (entry is Map) {
            final item =
                _CmsItem.fromJson(Map<String, dynamic>.from(entry));
            if (item.key.isNotEmpty && item.key != 'announcement_banner') {
              items.add(item);
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : e.toString();
        _loading = false;
      });
    }
  }

  List<_CmsItem> get _filteredItems {
    if (_tab == 'all') return _items;
    if (_tab == 'rules') {
      return _items
          .where((i) =>
              i.category == 'general' ||
              i.category == 'contact' ||
              i.category == 'legal' ||
              i.category == 'rules')
          .toList();
    }
    return _items.where((i) => i.category == _tab).toList();
  }

  Future<void> _saveItem({
    required bool isNew,
    required String key,
    required String title,
    required String content,
    required String category,
  }) async {
    final api = context.read<ApiClient>();
    try {
      if (isNew) {
        await api.post('/api/admin/static-content', body: {
          'key': key,
          'title': title,
          'content': content,
          'category': category,
        });
      } else {
        // The backend only registers PATCH for this route (web uses
        // PATCH too); ApiClient.patch carries the admin token.
        await api.patch('/api/admin/static-content/$key', body: {
          'title': title,
          'content': content,
          'category': category,
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved.')),
      );
      await _loadItems();
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  e is ApiException ? e.message : 'Failed to save item')),
        );
      }
    }
  }

  Future<void> _deleteItem(String key) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface3,
        title: const Text('Delete item?'),
        content: Text("Are you sure you want to delete content entry '$key'?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await context.read<ApiClient>().delete('/api/admin/static-content/$key');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Item '$key' deleted.")),
      );
      await _loadItems();
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  e is ApiException ? e.message : 'Failed to delete item')),
        );
      }
    }
  }

  void _openEditDialog({_CmsItem? item}) {
    final isNew = item == null;
    final keyController = TextEditingController(text: item?.key ?? '');
    final titleController = TextEditingController(text: item?.title ?? '');
    final contentController =
        TextEditingController(text: item?.content ?? '');
    final categoryController = TextEditingController(
        text: item?.category ?? (_tab == 'all' ? 'general' : _tab));
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text(isNew ? 'New content item' : 'Edit ${item!.key}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isNew)
                TextField(
                  controller: keyController,
                  decoration: const InputDecoration(labelText: 'Key'),
                ),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: categoryController,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: contentController,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Content',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () {
              final key = keyController.text.trim();
              if (isNew && key.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Key is required.')),
                );
                return;
              }
              Navigator.of(ctx).pop();
              _saveItem(
                isNew: isNew,
                key: isNew ? key : item!.key,
                title: titleController.text.trim(),
                content: contentController.text,
                category: categoryController.text.trim(),
              );
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------- DB explorer ---

  List<League> _parseLeagues(dynamic data) {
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

  Future<void> _loadDbLeagues() async {
    final api = context.read<ApiClient>();
    setState(() => _loadingDb = true);
    try {
      dynamic data;
      try {
        data = await api.get('/leagues');
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          data = await api.get('/api/leagues');
        } else {
          rethrow;
        }
      }
      if (!mounted) return;
      setState(() {
        _dbLeagues = _parseLeagues(data);
        _loadingDb = false;
      });
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (mounted) setState(() => _loadingDb = false);
    }
  }

  Future<void> _loadDbSeasons(String leagueId) async {
    final api = context.read<ApiClient>();
    setState(() {
      _loadingSeasons = true;
      _dbSeasons = const [];
      _dbSeasonId = null;
      _dbMatches = const [];
    });
    try {
      dynamic data;
      try {
        data = await api.get('/leagues/$leagueId/seasons');
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          data = await api.get('/api/leagues/$leagueId/seasons');
        } else {
          rethrow;
        }
      }
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final raw = map['seasons'] ?? map['data'];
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
        _dbSeasons = seasons;
        _loadingSeasons = false;
      });
      // A league with no seasons still has matches: load them unfiltered.
      if (seasons.isEmpty) {
        setState(() => _dbSeasonId = 'all');
        await _loadDbMatches(leagueId, null);
      }
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (mounted) setState(() => _loadingSeasons = false);
    }
  }

  Future<void> _loadDbMatches(String leagueId, String? seasonId) async {
    final api = context.read<ApiClient>();
    setState(() => _loadingMatches = true);
    try {
      final query = <String, dynamic>{'all': 1};
      if (seasonId != null && seasonId != 'all') {
        query['seasonId'] = seasonId;
      }
      dynamic data;
      try {
        data = await api.get('/leagues/$leagueId/matches', query: query);
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          data = await api.get('/api/leagues/$leagueId/matches',
              query: query);
        } else {
          rethrow;
        }
      }
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      final raw = map['matches'] ?? map['data'];
      final matches = <Match>[];
      if (raw is List) {
        for (final entry in raw) {
          if (entry is Map) {
            matches.add(Match.fromJson(Map<String, dynamic>.from(entry)));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _dbMatches = matches;
        _loadingMatches = false;
      });
    } catch (e) {
      if (_isAuthError(e)) {
        _goToAdminLogin();
        return;
      }
      if (mounted) setState(() => _loadingMatches = false);
    }
  }

  Future<void> _onDbLeagueChanged(String? id) async {
    if (id == null) return;
    setState(() => _dbLeagueId = id);
    await _loadDbSeasons(id);
  }

  Future<void> _onDbSeasonChanged(String? id) async {
    if (id == null || _dbLeagueId == null) return;
    setState(() => _dbSeasonId = id);
    await _loadDbMatches(_dbLeagueId!, id == 'all' ? null : id);
  }

  // -------------------------------------------------------------- build ---

  Widget _sectionChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: _kSections.map((s) {
          final selected = _tab == s.id;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                s.label,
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
              onSelected: (_) => setState(() => _tab = s.id),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _dbExplorer() {
    final section =
        _kSections.firstWhere((s) => s.id == 'db_explorer');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(section.description, style: AppText.dim),
        ),
        if (_loadingDb)
          const Padding(
            padding: EdgeInsets.all(24),
            child: LoadingView(message: 'Loading leagues...'),
          )
        else if (_dbLeagues.isEmpty)
          const EmptyView(
            message: 'No leagues in the database.',
            icon: Icons.sports_soccer_outlined,
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: DropdownButtonFormField<String>(
              value: _dbLeagueId,
              decoration: const InputDecoration(
                labelText: 'League',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: _dbLeagues
                  .map((l) => DropdownMenuItem(
                        value: l.id,
                        child: Text(
                          l.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: _onDbLeagueChanged,
            ),
          ),
        if (_dbLeagueId != null) ...[
          if (_loadingSeasons)
            const Padding(
              padding: EdgeInsets.all(24),
              child: LoadingView(message: 'Loading seasons...'),
            )
          else if (_dbSeasons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: DropdownButtonFormField<String>(
                value: _dbSeasonId,
                decoration: const InputDecoration(
                  labelText: 'Season',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('All Seasons'),
                  ),
                  ..._dbSeasons.map((s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          s.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )),
                ],
                onChanged: _onDbSeasonChanged,
              ),
            ),
          if (_dbSeasonId != null) ...[
            if (_loadingMatches)
              const Padding(
                padding: EdgeInsets.all(24),
                child: LoadingView(message: 'Loading matches...'),
              )
            else if (_dbMatches.isEmpty)
              const EmptyView(
                message: 'No matches for this season.',
                icon: Icons.sports_soccer_outlined,
              )
            else
              ..._dbMatches.map((m) => CfCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.home}  vs  ${m.away}',
                                style: AppText.cardTitle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (m.date.isNotEmpty)
                                    m.date.length >= 10
                                        ? m.date.substring(0, 10)
                                        : m.date,
                                  if (m.status.isNotEmpty) m.status,
                                  if (m.leagueName.isNotEmpty) m.leagueName,
                                ].join('  •  '),
                                style: AppText.smallDim,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          m.scoreLine,
                          style: AppText.cardTitle.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  )),
          ],
        ],
      ],
    );
  }

  Widget _cmsTab() {
    final section = _kSections.firstWhere((s) => s.id == _tab);
    final items = _filteredItems;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(section.description, style: AppText.dim),
              ),
              IconButton(
                tooltip: 'Add item',
                onPressed: () => _openEditDialog(),
                icon: const Icon(Icons.add, color: AppColors.primary),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loadItems,
                icon: const Icon(Icons.refresh, color: AppColors.textDim),
              ),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: LoadingView(message: 'Loading content...'),
          )
        else if (items.isEmpty)
          const EmptyView(
            message: 'No content items in this section.',
            icon: Icons.article_outlined,
          )
        else
          ...items.map((item) => CfCard(
                onTap: () => _openEditDialog(item: item),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title.isNotEmpty ? item.title : item.key,
                            style: AppText.cardTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Key: ${item.key}'
                            '${item.category.isNotEmpty ? '  •  ${item.category}' : ''}',
                            style: AppText.smallDim,
                          ),
                          if (item.content.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              item.content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.smallDim,
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => _deleteItem(item.key),
                      icon: const Icon(Icons.delete_outline,
                          color: AppColors.error),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAdmin) {
      return const Scaffold(
        body: LoadingView(message: 'Checking admin access...'),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('ADMIN DASHBOARD'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              await context.read<AuthService>().logout();
              if (mounted) {
                Navigator.pushReplacementNamed(context, Routes.adminLogin);
              }
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _error != null && _items.isEmpty && _tab != 'db_explorer'
          ? ErrorView(message: _error!, onRetry: _loadItems)
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionChips(),
                  if (_error != null && _tab == 'db_explorer')
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!, style: AppText.dim),
                    ),
                  if (_tab == 'db_explorer') _dbExplorer() else _cmsTab(),
                ],
              ),
            ),
    );
  }
}
