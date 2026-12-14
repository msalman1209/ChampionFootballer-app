import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/push_notifications.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// My profile — mirrors the website's /profile page
/// (src/app/profile/_components/index.tsx, settings view).
///
/// Data (all live):
///   GET /profile            -> { user }
///   GET /profile/statistics -> { statistics: { totalMatches, homeMatches,
///                                awayMatches } }
///   GET /profile/leagues    -> { leagues: { joined: [], managed: [] } }
///   GET /profile/matches    -> { matches: { home: [], away: [],
///                                available: [] } }
///
/// Edit profile: the website's working call is PATCH /profile
/// (web frontend src/lib/api.ts standalone `updateProfile`), and the
/// backend only registers PATCH /profile — there is no PUT route.
/// ApiClient has no patch method and is a shared file, so this screen
/// performs the PATCH with package:http directly, reusing the ApiClient
/// base URL and token.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileMatchRow {
  _ProfileMatchRow({
    required this.id,
    required this.date,
    required this.homeTeamName,
    required this.awayTeamName,
    this.homeGoals,
    this.awayGoals,
    this.leagueName = '',
    this.leagueId = '',
    this.isHome = true,
  });

  factory _ProfileMatchRow.fromJson(
      Map<String, dynamic> m, bool isHome) {
    return _ProfileMatchRow(
      id: (m['id'] ?? m['_id'] ?? '').toString(),
      date: (m['date'] ?? m['matchDate'] ?? '').toString(),
      homeTeamName: (m['homeTeamName'] ?? m['homeTeam'] ?? m['home'] ?? '')
          .toString(),
      awayTeamName: (m['awayTeamName'] ?? m['awayTeam'] ?? m['away'] ?? '')
          .toString(),
      homeGoals: m['homeTeamGoals'] == null
          ? null
          : int.tryParse(m['homeTeamGoals'].toString()),
      awayGoals: m['awayTeamGoals'] == null
          ? null
          : int.tryParse(m['awayTeamGoals'].toString()),
      leagueName: (m['leagueName'] ??
              (m['league'] is Map ? (m['league'] as Map)['name'] : '') ??
              '')
          .toString(),
      leagueId: (m['leagueId'] ?? '').toString(),
      isHome: isHome,
    );
  }

  final String id;
  final String date;
  final String homeTeamName;
  final String awayTeamName;
  final int? homeGoals;
  final int? awayGoals;
  final String leagueName;
  final String leagueId;
  final bool isHome;

  String get scoreLine =>
      homeGoals != null && awayGoals != null
          ? '$homeGoals - $awayGoals'
          : 'vs';

  DateTime? get dateTime => DateTime.tryParse(date);
}

class _ProfileScreenState extends State<ProfileScreen> {
  User? _user;
  Map<String, dynamic> _statistics = const {};
  List<League> _joinedLeagues = const [];
  List<League> _managedLeagues = const [];
  List<_ProfileMatchRow> _matches = const [];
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
        api.get('/profile'),
        api.get('/profile/statistics'),
        api.get('/profile/leagues'),
        api.get('/profile/matches'),
      ]);
      final profile = _asMap(results[0]);
      final stats = _asMap(_asMap(results[1])['statistics']);
      final leagues = _asMap(_asMap(results[2])['leagues']);
      final matches = _asMap(_asMap(results[3])['matches']);
      final joined = _asMaps(leagues['joined'])
          .map(League.fromJson)
          .toList();
      final managed = _asMaps(leagues['managed'])
          .map(League.fromJson)
          .toList();
      final rows = <_ProfileMatchRow>[
        ..._asMaps(matches['home'])
            .map((m) => _ProfileMatchRow.fromJson(m, true)),
        ..._asMaps(matches['away'])
            .map((m) => _ProfileMatchRow.fromJson(m, false)),
      ]..sort((a, b) {
          final da = a.dateTime;
          final db = b.dateTime;
          if (da == null || db == null) return b.date.compareTo(a.date);
          return db.compareTo(da);
        });
      if (!mounted) return;
      setState(() {
        _user = User.fromJson(_asMap(profile['user']));
        _statistics = stats;
        _joinedLeagues = joined;
        _managedLeagues = managed;
        _matches = rows;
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

  Future<void> _saveProfile(Map<String, dynamic> body) async {
    final api = context.read<ApiClient>();
    try {
      final updated = await _patchJson(api, '/profile', body);
      final userMap = _asMap(updated['user']);
      if (!mounted) return;
      if (userMap.isNotEmpty) {
        setState(() => _user = User.fromJson(userMap));
      }
      // Refresh the cached session user so the rest of the app sees the
      // new name / position.
      try {
        await context.read<AuthService>().init();
      } catch (_) {
        // Non-fatal: the local header already shows the new values.
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Sign out?',
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              color: AppColors.text,
            )),
        content: const Text(
          'You will need to sign in again to use the app.',
          style: AppText.dim,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'SIGN OUT',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AuthService>().logout();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('MY PROFILE')),
      body: _loading
          ? const LoadingView(message: 'Loading profile...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _user == null
                  ? const EmptyView(message: 'Profile not found')
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppColors.primary,
                      child: _buildBody(),
                    ),
    );
  }

  Widget _buildBody() {
    final user = _user!;
    final tier = XpTier.of(user.xp);
    final managedIds = _managedLeagues.map((l) => l.id).toSet();
    final recentMatches = _matches.take(10).toList();
    return ListView(
      children: [
        // ---- Header ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Avatar(
                name: user.fullName,
                imageUrl: user.avatarUrl,
                radius: 46,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName.toUpperCase(),
                      style: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (user.position.isNotEmpty ||
                        user.positionType.isNotEmpty)
                      Text(
                        (user.position.isNotEmpty
                                ? user.position
                                : user.positionType)
                            .toUpperCase(),
                        style: const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.text,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        XpStar(size: 22, color: _hexColor(tier.starColor)),
                        const SizedBox(width: 6),
                        Text(
                          tier.title,
                          style: TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: _hexColor(tier.cardColor),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${user.xp} XP',
                          style: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppColors.gold,
                          ),
                        ),
                      ],
                    ),
                    if (user.country.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.public,
                              size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Text(user.country, style: AppText.smallDim),
                        ],
                      ),
                    ],
                    if (user.email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(user.email, style: AppText.smallDim),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _user == null
                  ? null
                  : () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: AppColors.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                              top: Radius.circular(20)),
                        ),
                        builder: (context) => Padding(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.of(context)
                                .viewInsets
                                .bottom,
                          ),
                          child: _EditProfileSheet(
                            user: user,
                            onSave: (body) async {
                              Navigator.pop(context);
                              await _saveProfile(body);
                            },
                          ),
                        ),
                      ),
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('EDIT PROFILE'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: const BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        // ---- Statistics ----
        const SectionHeader(title: 'Statistics'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _StatTile(
                label: 'TOTAL MATCHES',
                value: '${_asInt(_statistics['totalMatches'])}',
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'HOME',
                value: '${_asInt(_statistics['homeMatches'])}',
              ),
              const SizedBox(width: 8),
              _StatTile(
                label: 'AWAY',
                value: '${_asInt(_statistics['awayMatches'])}',
              ),
            ],
          ),
        ),
        // ---- My Leagues ----
        const SectionHeader(title: 'My Leagues'),
        if (_joinedLeagues.isEmpty && _managedLeagues.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'You have not joined any league yet.',
              style: AppText.dim,
            ),
          )
        else
          ...{
            for (final l in _joinedLeagues) l.id: l,
            for (final l in _managedLeagues) l.id: l,
          }.values.map((league) => CfCard(
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.leagueDetail,
                  arguments: league.id,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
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
                            '${league.memberCount} players',
                            style: AppText.smallDim,
                          ),
                        ],
                      ),
                    ),
                    if (managedIds.contains(league.id))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'ADMIN',
                          style: TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right,
                        color: AppColors.textMuted, size: 20),
                  ],
                ),
              )),
        // ---- My Matches ----
        SectionHeader(
          title: 'My Matches',
          action: _matches.length > 10 ? 'SEE ALL' : null,
          onAction: _matches.length > 10
              ? () =>
                  Navigator.pushNamed(context, Routes.matches)
              : null,
        ),
        if (_matches.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'No matches played yet.',
              style: AppText.dim,
            ),
          )
        else
          ...recentMatches.map((m) => CfCard(
                onTap: m.id.isEmpty
                    ? null
                    : () => Navigator.pushNamed(
                          context,
                          Routes.matchDetail,
                          arguments: m.id,
                        ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${m.homeTeamName} vs ${m.awayTeamName}',
                            style: AppText.cardTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (m.leagueName.isNotEmpty)
                                m.leagueName,
                              if (m.dateTime != null)
                                DateFormat('d MMM yyyy')
                                    .format(m.dateTime!),
                              m.isHome ? 'Home' : 'Away',
                            ].join('  •  '),
                            style: AppText.smallDim,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      m.scoreLine,
                      style: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right,
                        color: AppColors.textMuted, size: 20),
                  ],
                ),
              )),
        // ---- Push notification settings ----
        const _NotificationSettingsSection(),
        // ---- Sign out ----
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _signOut,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('SIGN OUT'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: AppText.smallDim),
          ],
        ),
      ),
    );
  }
}

/// Edit profile sheet — name / position type / position / country.
/// Mirrors the website's position options
/// (src/app/profile/_components/index.tsx positionOptionsMap).
class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.user, required this.onSave});

  final User user;
  final Future<void> Function(Map<String, dynamic> body) onSave;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

const _positionOptions = <String, List<String>>{
  'Goalkeeper': ['Goalkeeper (GK)'],
  'Defender': [
    'Center-Back (CB)',
    'Right-Back (RB)',
    'Left-Back (LB)',
    'Right Wing-back (RWB)',
    'Left Wing-back (LWB)',
  ],
  'Midfielder': [
    'Central Midfielder (CM)',
    'Defensive Midfielder (CDM)',
    'Attacking Midfielder (CAM)',
    'Right Midfielder (RM)',
    'Left Midfielder (LM)',
  ],
  'Forward': [
    'Striker (ST)',
    'Central Forward (CF)',
    'Right Forward (RF)',
    'Left Forward (LF)',
    'Right Winger (RW)',
    'Left Winger (LW)',
  ],
};

const _positionTypes = [
  'Goalkeeper',
  'Defender',
  'Midfielder',
  'Forward',
];

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _country;
  String _positionType = '';
  String _position = '';
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _firstName =
        TextEditingController(text: widget.user.firstName);
    _lastName = TextEditingController(text: widget.user.lastName);
    _country = TextEditingController(text: widget.user.country);
    _positionType = widget.user.positionType;
    if (!_positionTypes.contains(_positionType)) {
      _positionType = _inferType(widget.user.position);
    }
    _position = widget.user.position;
    // Guard: a stored position string that is not one of the dropdown
    // options would crash DropdownButtonFormField — reset it instead.
    if (_position.isNotEmpty && !_positionsForType.contains(_position)) {
      _position = '';
    }
  }

  static String _inferType(String position) {
    for (final entry in _positionOptions.entries) {
      if (entry.value.contains(position)) return entry.key;
    }
    return '';
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _country.dispose();
    super.dispose();
  }

  List<String> get _positionsForType =>
      _positionType.isEmpty ? const [] : _positionOptions[_positionType]!;

  Future<void> _save() async {
    final firstName = _firstName.text.trim();
    final lastName = _lastName.text.trim();
    if (firstName.isEmpty) {
      setState(() => _error = 'First name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'firstName': firstName,
        'lastName': lastName,
        'position': _position,
        'positionType': _positionType,
        'country': _country.text.trim(),
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Edit Profile', style: AppText.sectionTitle),
          const SizedBox(height: 16),
          TextField(
            controller: _firstName,
            decoration: const InputDecoration(labelText: 'First name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _lastName,
            decoration: const InputDecoration(labelText: 'Last name'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _positionType.isEmpty ? null : _positionType,
            decoration:
                const InputDecoration(labelText: 'Position type'),
            items: _positionTypes
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _positionType = v;
                if (!_positionsForType.contains(_position)) {
                  _position = '';
                }
              });
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _position.isEmpty ? null : _position,
            decoration: const InputDecoration(labelText: 'Position'),
            items: _positionsForType
                .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() => _position = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _country,
            decoration: const InputDecoration(labelText: 'Country'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.error)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'SAVING...' : 'SAVE CHANGES'),
            ),
          ),
        ],
      ),
    );
  }
}

Map<String, dynamic> _asMap(dynamic v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> _asMaps(dynamic v) {
  if (v is List) {
    return v
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  return const [];
}

int _asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

Color _hexColor(String hex, [Color fallback = AppColors.primary]) {
  var h = hex.replaceAll('#', '').trim();
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return fallback;
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(v);
}

/// PATCH helper: ApiClient has no patch method (shared file), and the
/// backend only registers PATCH /profile — so this screen issues the
/// PATCH directly with the client's base URL and token.
Future<Map<String, dynamic>> _patchJson(
    ApiClient api, String path, Map<String, dynamic> body) async {
  final uri = Uri.parse('${api.baseUrl}$path');
  final headers = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };
  final token = api.token;
  if (token != null && token.isNotEmpty) {
    headers['Authorization'] = 'Bearer $token';
  }
  final res =
      await http.patch(uri, headers: headers, body: jsonEncode(body));
  final decoded = res.body.isEmpty ? null : jsonDecode(res.body);
  if (res.statusCode >= 200 && res.statusCode < 300) {
    return decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
  }
  final message = decoded is Map
      ? (decoded['error'] ??
          decoded['message'] ??
          'Update failed (${res.statusCode})')
      : 'Update failed (${res.statusCode})';
  throw ApiException(message.toString(), res.statusCode);
}

/// Push notification preferences: three independent category switches
/// (match reminders / stats & voting reminders / achievements), backed
/// by GET/PUT /notifications/preferences. Changes take effect
/// immediately; the backend checks them at send time.
class _NotificationSettingsSection extends StatefulWidget {
  const _NotificationSettingsSection();

  @override
  State<_NotificationSettingsSection> createState() =>
      _NotificationSettingsSectionState();
}

class _NotificationSettingsSectionState
    extends State<_NotificationSettingsSection> {
  bool _loading = true;
  bool _enabling = false;
  PushPermissionState _permission = PushPermissionState.notDetermined;
  NotificationPreferences? _preferences;

  PushNotificationService get _push =>
      context.read<PushNotificationService>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final permission = await _push.permissionState();
    final preferences = await _push.fetchPreferences();
    if (!mounted) return;
    setState(() {
      _permission = permission;
      _preferences = preferences;
      _loading = false;
    });
  }

  Future<void> _enable() async {
    setState(() => _enabling = true);
    final state = await _push.requestPermissionAndRegister();
    if (!mounted) return;
    setState(() {
      _permission = state;
      _enabling = false;
    });
    if (state == PushPermissionState.granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Push notifications enabled')),
      );
    }
  }

  Future<void> _toggle(
    String key,
    bool value,
    NotificationPreferences updated,
  ) async {
    final previous = _preferences;
    setState(() => _preferences = updated);
    final ok = await _push.updatePreferences({key: value});
    if (!mounted) return;
    if (!ok) {
      setState(() => _preferences = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not update notification settings. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = _permission != PushPermissionState.notConfigured;
    final preferences = _preferences;
    // Switches stay usable while permission is pending/denied (the
    // preference is stored server-side and applies once permission is
    // granted), but are disabled until Firebase is set up.
    final switchesEnabled = configured && preferences != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Push Notifications'),
        CfCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(
                        color: AppColors.primary),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!configured)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Push notifications are not set up yet.',
                          style: AppText.dim,
                        ),
                      ),
                    if (configured &&
                        _permission == PushPermissionState.denied)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Notifications are turned off for this app. '
                          'Enable them in your device settings to receive '
                          'push notifications.',
                          style: AppText.dim,
                        ),
                      ),
                    if (configured &&
                        _permission != PushPermissionState.granted)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _enabling ? null : _enable,
                            icon: _enabling
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.notifications_active_outlined,
                                    size: 18),
                            label: const Text('ENABLE NOTIFICATIONS'),
                          ),
                        ),
                      ),
                    if (preferences == null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Could not load notification settings.',
                                style: AppText.dim,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() => _loading = true);
                                _load();
                              },
                              child: const Text('RETRY'),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      _switchTile(
                        title: 'Match reminders',
                        subtitle:
                            '24 hours and 1 hour before kick-off',
                        value: preferences.matchReminders,
                        enabled: switchesEnabled,
                        onChanged: (value) => _toggle(
                          'matchReminders',
                          value,
                          preferences.copyWith(matchReminders: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _switchTile(
                        title: 'Match statistics & voting reminders',
                        subtitle:
                            'When the score is added and 24 hours after '
                            'the match',
                        value: preferences.statsReminders,
                        enabled: switchesEnabled,
                        onChanged: (value) => _toggle(
                          'statsReminders',
                          value,
                          preferences.copyWith(statsReminders: value),
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _switchTile(
                        title: 'Achievements & ranking updates',
                        subtitle:
                            'Achievement unlocks and ranking milestones',
                        value: preferences.achievements,
                        enabled: switchesEnabled,
                        onChanged: (value) => _toggle(
                          'achievements',
                          value,
                          preferences.copyWith(achievements: value),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _switchTile({
    required String title,
    required String subtitle,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(title, style: AppText.cardTitle),
      subtitle: Text(subtitle, style: AppText.smallDim),
      value: value,
      onChanged: enabled ? onChanged : null,
      activeThumbColor: AppColors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    );
  }
}
