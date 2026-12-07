import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Home page — mirrors the website's /home: hero, quick actions
/// (Create League / Join League), "My Leagues" from the API and a
/// preview of all leagues. Data comes from the live backend.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<League> _myLeagues = [];
  List<League> _allLeagues = [];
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
        api.get('/profile/leagues').catchError((_) => null),
        api.get('/leagues').catchError((_) => null),
      ]);
      final myRaw = results[0];
      final allRaw = results[1];
      List<League> parse(dynamic data) {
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

      if (!mounted) return;
      setState(() {
        _myLeagues = parse(myRaw);
        _allLeagues = parse(allRaw);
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

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthService>().user;
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView(
        children: [
          // Hero — same copy as the website landing hero.
          Container(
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
                const Text(
                  'WHERE CHAMPIONS\nARE MADE!',
                  style: TextStyle(
                    fontFamily: 'Anton',
                    fontSize: 34,
                    height: 1.1,
                    color: AppColors.text,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Welcome back, ${user?.firstName ?? 'Champion'} — create matches, track performance, and claim bragging rights!',
                  style: AppText.dim,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {},
                        child: const Text('CREATE LEAGUE'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pushNamed(
                            context, Routes.joinLeague),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.text,
                          side:
                              const BorderSide(color: AppColors.primary),
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('JOIN LEAGUE'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: LoadingView(message: 'Loading your leagues...'),
            )
          else if (_error != null)
            ErrorView(message: _error!, onRetry: _load)
          else ...[
            if (_myLeagues.isNotEmpty) ...[
              SectionHeader(
                title: 'My Leagues',
                action: 'SEE ALL',
                onAction: () {},
              ),
              ..._myLeagues.map(_leagueTile),
            ],
            SectionHeader(
              title: 'All Leagues',
              action: 'SEE ALL',
              onAction: () {},
            ),
            if (_allLeagues.isEmpty)
              const EmptyView(
                  message: 'No leagues yet. Create one to get started!',
                  icon: Icons.shield_outlined)
            else
              ..._allLeagues.take(5).map(_leagueTile),
          ],

          SectionHeader(title: 'Explore', action: null),
          _exploreTile(context, Icons.emoji_events_outlined, 'Rewards',
              'Earn XP badges for your performances', Routes.rewards),
          _exploreTile(context, Icons.workspace_premium_outlined,
              'Trophy Room', 'Your trophies and achievements',
              Routes.trophyRoom),
          _exploreTile(context, Icons.sports_soccer_outlined, 'Dream Team',
              'Your best XI from all leagues', Routes.dreamTeam),
          _exploreTile(context, Icons.public_outlined, 'World Ranking',
              'Where you stand in the world', Routes.worldRanking),
          _exploreTile(context, Icons.leaderboard_outlined, 'Leaderboard',
              'Top players across leagues', Routes.leaderboard),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _leagueTile(League league) {
    return CfCard(
      onTap: () => Navigator.pushNamed(context, Routes.leagueDetail,
          arguments: league.id),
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
                  fontWeight: FontWeight.w900, color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(league.name, style: AppText.cardTitle),
                if (league.season.isNotEmpty)
                  Text(league.season, style: AppText.smallDim),
              ],
            ),
          ),
          Text(
            '${league.memberCount} players',
            style: AppText.smallDim,
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right,
              color: AppColors.textMuted, size: 20),
        ],
      ),
    );
  }

  Widget _exploreTile(BuildContext context, IconData icon, String title,
      String subtitle, String route) {
    return CfCard(
      onTap: () => Navigator.pushNamed(context, route),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.surface2,
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.cardTitle),
                Text(subtitle, style: AppText.smallDim),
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
