/// Route names for the whole app. They mirror the website's routes
/// (Next.js src/app/...): /home, /all-leagues, /league/[id],
/// /all-matches, /match/[id], /player/[id], /player/[id]/career,
/// /dream-team, /rewards, /trophy-room, /world-ranking,
/// /leader-board, /all-players, /profile, /join-league,
/// /admin/login, /admin/dashboard, /about, /contact, /privacy, /terms.
class Routes {
  Routes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String home = '/home';
  static const String leagues = '/all-leagues';
  static const String leagueDetail = '/league';
  static const String matches = '/all-matches';
  static const String matchDetail = '/match';
  static const String matchPlay = '/match-play';
  static const String matchEdit = '/match-edit';
  static const String players = '/all-players';
  static const String playerDetail = '/player';
  static const String playerCareer = '/player-career';
  static const String dreamTeam = '/dream-team';
  static const String rewards = '/rewards';
  static const String trophyRoom = '/trophy-room';
  static const String worldRanking = '/world-ranking';
  static const String leaderboard = '/leader-board';
  static const String profile = '/profile';
  static const String joinLeague = '/join-league';
  static const String adminLogin = '/admin/login';
  static const String adminDashboard = '/admin/dashboard';
  static const String about = '/about';
  static const String contact = '/contact';
  static const String privacy = '/privacy';
  static const String terms = '/terms';
}
