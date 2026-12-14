import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/api.dart';
import 'core/auth.dart';
import 'core/push_notifications.dart';
import 'core/routes.dart';
import 'core/theme.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/admin_login_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dreamteam/dream_team_screen.dart';
import 'screens/league/all_leagues_screen.dart';
import 'screens/league/join_league_screen.dart';
import 'screens/league/league_detail_screen.dart';
import 'screens/match/all_matches_screen.dart';
import 'screens/match/edit_match_screen.dart';
import 'screens/match/match_detail_screen.dart';
import 'screens/match/match_play_screen.dart';
import 'screens/placeholder_screen.dart';
import 'screens/player/all_players_screen.dart';
import 'screens/player/player_career_screen.dart';
import 'screens/player/player_profile_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/ranking/leaderboard_screen.dart';
import 'screens/ranking/world_ranking_screen.dart';
import 'screens/rewards/rewards_screen.dart';
import 'screens/shell.dart';
import 'screens/static/static_pages.dart';
import 'screens/trophyroom/trophy_room_screen.dart';

/// Champion Footballer — Flutter app entry point.
/// Same UI, same Woodford Bourne Pro fonts, same live backend as
/// championfootballer.com (https://cfbackend.championfootballer.co.uk).
/// Global navigator key so push notification taps can deep-link to the
/// relevant screen (match / add stats / rewards).
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  final pushNotifications = PushNotificationService(api);
  final auth = AuthService(api, pushNotifications: pushNotifications)
    ..init();
  // Non-blocking and guarded: if Firebase is not configured yet
  // (no google-services.json) push simply stays disabled.
  unawaited(pushNotifications.init(navigatorKey: navigatorKey));
  runApp(ChampionFootballerApp(
    api: api,
    auth: auth,
    pushNotifications: pushNotifications,
  ));
}

class ChampionFootballerApp extends StatelessWidget {
  const ChampionFootballerApp({
    super.key,
    required this.api,
    required this.auth,
    required this.pushNotifications,
  });

  final ApiClient api;
  final AuthService auth;
  final PushNotificationService pushNotifications;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        Provider<PushNotificationService>.value(value: pushNotifications),
        ChangeNotifierProvider<AuthService>.value(value: auth),
      ],
      child: MaterialApp(
        title: 'Champion Footballer',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.dark,
        home: const _Gate(),
        routes: {
          Routes.login: (_) => const LoginScreen(),
          Routes.home: (_) => const MainShell(),
          Routes.leagues: (_) => const AllLeaguesScreen(),
          Routes.matches: (_) => const AllMatchesScreen(),
          Routes.players: (_) => const AllPlayersScreen(),
          Routes.profile: (_) => const ProfileScreen(),
          Routes.rewards: (_) => const RewardsScreen(),
          Routes.trophyRoom: (_) => const TrophyRoomScreen(),
          Routes.dreamTeam: (_) => const DreamTeamScreen(),
          Routes.worldRanking: (_) => const WorldRankingScreen(),
          Routes.leaderboard: (_) => const LeaderboardScreen(),
          Routes.joinLeague: (_) => const JoinLeagueScreen(),
          Routes.about: (_) => const AboutScreen(),
          Routes.contact: (_) => const ContactScreen(),
          Routes.privacy: (_) => const PrivacyScreen(),
          Routes.terms: (_) => const TermsScreen(),
          Routes.adminLogin: (_) => const AdminLoginScreen(),
          Routes.adminDashboard: (_) => const AdminDashboardScreen(),
        },
        onGenerateRoute: (settings) {
          // Detail routes carry an id in settings.arguments:
          // /league, /match, /match-play, /match-edit,
          // /player, /player-career.
          switch (settings.name) {
            case Routes.leagueDetail:
              return MaterialPageRoute(
                builder: (_) => LeagueDetailScreen(
                    leagueId: settings.arguments as String),
                settings: settings,
              );
            case Routes.matchDetail:
              return MaterialPageRoute(
                builder: (_) => MatchDetailScreen(
                    matchId: settings.arguments as String),
                settings: settings,
              );
            case Routes.matchPlay:
              return MaterialPageRoute(
                builder: (_) => MatchPlayScreen(
                    matchId: settings.arguments as String),
                settings: settings,
              );
            case Routes.matchEdit:
              return MaterialPageRoute(
                builder: (_) => EditMatchScreen(
                    matchId: settings.arguments as String),
                settings: settings,
              );
            case Routes.playerDetail:
              return MaterialPageRoute(
                builder: (_) => PlayerProfileScreen(
                    playerId: settings.arguments as String),
                settings: settings,
              );
            case Routes.playerCareer:
              return MaterialPageRoute(
                builder: (_) => PlayerCareerScreen(
                    playerId: settings.arguments as String),
                settings: settings,
              );
          }
          return null;
        },
      ),
    );
  }
}

/// Shows the login screen until the saved session is restored,
/// then the main shell. Mirrors the website's auth gate.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    if (!auth.initialised) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    return auth.isLoggedIn ? const MainShell() : const LoginScreen();
  }
}
