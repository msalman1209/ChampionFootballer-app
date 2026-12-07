import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/auth.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'home/home_screen.dart';
import 'league/all_leagues_screen.dart';
import 'match/all_matches_screen.dart';
import 'player/all_players_screen.dart';
import 'profile/profile_screen.dart';

/// App shell after login: bottom navigation like the mobile website,
/// plus a drawer for the remaining sections (Rewards, Trophy Room,
/// Dream Team, World Ranking, Leaderboard, About, Contact).
///
/// Tabs mirror the website navbar: Home, Leagues, Matches, Players,
/// Profile. The other sections live in the drawer and in the router.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _titles = [
    'HOME',
    'LEAGUES',
    'MATCHES',
    'PLAYERS',
    'PROFILE',
  ];

  Widget _pageFor(int index) {
    switch (index) {
      case 0:
        return const HomeScreen();
      case 1:
        return const AllLeaguesScreen();
      case 2:
        return const AllMatchesScreen();
      case 3:
        return const AllPlayersScreen();
      case 4:
        return const ProfileScreen();
      default:
        return const HomeScreen();
    }
  }

  /// Players and Profile bring their own AppBar; the shell hides its
  /// own bar on those tabs so the two bars don't stack.
  bool get _ownsAppBar => _index == 3 || _index == 4;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final user = auth.user;
    return Scaffold(
      appBar: _ownsAppBar
          ? null
          : AppBar(
              title: const Text('CHAMPION FOOTBALLER'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.emoji_events_outlined),
                  tooltip: 'Rewards',
                  onPressed: () =>
                      Navigator.pushNamed(context, Routes.rewards),
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  tooltip: 'Notifications',
                  onPressed: () {},
                ),
              ],
            ),
      drawer: Drawer(
        backgroundColor: AppColors.surface3,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration:
                  const BoxDecoration(color: AppColors.surface3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Avatar(
                      name: user?.fullName ?? 'CF',
                      imageUrl: user?.avatarUrl ?? '',
                      radius: 28),
                  const SizedBox(height: 10),
                  Text(user?.fullName ?? 'Champion Footballer',
                      style: AppText.cardTitle),
                  Text('${user?.xp ?? 0} XP',
                      style: const TextStyle(
                          color: AppColors.gold,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            _drawerItem(context, Icons.home_outlined, 'Home', Routes.home,
                () => setState(() => _index = 0)),
            _drawerItem(context, Icons.sports_soccer_outlined, 'Dream Team',
                Routes.dreamTeam, null),
            _drawerItem(context, Icons.emoji_events_outlined, 'Rewards',
                Routes.rewards, null),
            _drawerItem(context, Icons.workspace_premium_outlined,
                'Trophy Room', Routes.trophyRoom, null),
            _drawerItem(context, Icons.public_outlined, 'World Ranking',
                Routes.worldRanking, null),
            _drawerItem(context, Icons.leaderboard_outlined, 'Leaderboard',
                Routes.leaderboard, null),
            _drawerItem(context, Icons.group_add_outlined, 'Join League',
                Routes.joinLeague, null),
            const Divider(color: AppColors.border),
            _drawerItem(
                context, Icons.info_outlined, 'About', Routes.about, null),
            _drawerItem(context, Icons.mail_outlined, 'Contact',
                Routes.contact, null),
            _drawerItem(context, Icons.admin_panel_settings_outlined,
                'Admin', Routes.adminLogin, null),
            const Divider(color: AppColors.border),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.error),
              title: const Text('Sign Out',
                  style: TextStyle(color: AppColors.error)),
              onTap: () async {
                Navigator.pop(context);
                await context.read<AuthService>().logout();
              },
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _index,
        children: List.generate(5, _pageFor),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.shield_outlined),
              activeIcon: Icon(Icons.shield),
              label: 'Leagues'),
          BottomNavigationBarItem(
              icon: Icon(Icons.sports_soccer_outlined),
              activeIcon: Icon(Icons.sports_soccer),
              label: 'Matches'),
          BottomNavigationBarItem(
              icon: Icon(Icons.group_outlined),
              activeIcon: Icon(Icons.group),
              label: 'Players'),
          BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
  }

  Widget _drawerItem(BuildContext context, IconData icon, String label,
      String route, VoidCallback? onTap) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textDim),
      title: Text(label, style: AppText.cardTitle),
      onTap: onTap ??
          () {
            Navigator.pop(context);
            Navigator.pushNamed(context, route);
          },
    );
  }
}
