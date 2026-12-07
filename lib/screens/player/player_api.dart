import '../../core/api.dart';
import '../../core/models.dart';

/// Shared parsing + fetch helpers for the player screens.
///
/// Endpoints mirror the website (web frontend src/lib/api.ts `playerAPI`):
///   GET /players/{id}/profile?leagueId=&year=
///       -> { success, data: { player, leagues[], careerTimelineMatches[],
///          years[], allYears[], currentStats, accumulativeStats, trophies } }
///   GET /players/{id}/career-dashboard?leagueId=&year=&seasonId=
///       -> { success, data: { yourStats, lastPrev10, leagueComparisonRows,
///          topStrengths, focusSuggestion, playerMaxSingleMatchStats } }
///   GET /players/{id}/trophies?leagueId=&year=&seasonId=
///       -> { success, data: { trophies, counts } }
///   GET /players/{id}/history-records?leagueId=&year=&seasonId=
///       -> { success, data: { longestWinStreak, mostGoalsInLeague,
///          mostMotmInLeague, longestWinMargin, highestXpInLeague } }
///   GET /players/by-league?leagueId=&seasonId=
///       -> { success, players: [...] }
///   GET /leagues/user-leagues
///       -> { success, leagues: [...] }

int _asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

String _asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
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

/// One match in a player's career timeline, as returned by
/// GET /players/{id}/profile (leagues[].matches[] / careerTimelineMatches[]).
class ProfileMatch {
  ProfileMatch({
    required this.id,
    required this.date,
    this.leagueId = '',
    this.leagueName = '',
    this.seasonId = '',
    this.homeTeamName = '',
    this.awayTeamName = '',
    this.homeGoals = 0,
    this.awayGoals = 0,
    this.result = '',
    this.goals = 0,
    this.assists = 0,
    this.cleanSheets = 0,
    this.motmVotes = 0,
    this.xpAwarded = 0,
    this.achievementXp = 0,
    this.defensivePick = false,
    this.mentalityPick = false,
  });

  factory ProfileMatch.fromJson(Map<String, dynamic> m, String playerId) {
    final ps = _asMap(m['playerStats']);
    final defHome = _asString(m['homeDefensiveImpactId']);
    final defAway = _asString(m['awayDefensiveImpactId']);
    final menHome = _asString(m['homeMentalityId']);
    final menAway = _asString(m['awayMentalityId']);
    return ProfileMatch(
      id: _asString(m['id'] ?? m['_id']),
      date: _asString(m['date']),
      leagueId: _asString(m['leagueId']),
      leagueName: _asString(m['leagueName']),
      seasonId: _asString(m['seasonId']),
      homeTeamName: _asString(m['homeTeamName']),
      awayTeamName: _asString(m['awayTeamName']),
      homeGoals: _asInt(m['homeTeamGoals']),
      awayGoals: _asInt(m['awayTeamGoals']),
      result: _asString(m['result'] ?? ps['result']),
      goals: _asInt(ps['goals']),
      assists: _asInt(ps['assists']),
      cleanSheets: _asInt(ps['cleanSheets']),
      motmVotes: _asInt(ps['motmVotes']),
      xpAwarded: _asInt(ps['xpAwarded']),
      achievementXp: _asInt(ps['achievementXp']),
      defensivePick: playerId.isNotEmpty &&
          (defHome == playerId || defAway == playerId),
      mentalityPick: playerId.isNotEmpty &&
          (menHome == playerId || menAway == playerId),
    );
  }

  final String id;
  final String date;
  final String leagueId;
  final String leagueName;
  final String seasonId;
  final String homeTeamName;
  final String awayTeamName;
  final int homeGoals;
  final int awayGoals;
  final String result;
  final int goals;
  final int assists;
  final int cleanSheets;
  final int motmVotes;
  final int xpAwarded;
  final int achievementXp;
  final bool defensivePick;
  final bool mentalityPick;

  DateTime? get dateTime => DateTime.tryParse(date);

  bool get isWin => result == 'W';
  bool get isDraw => result == 'D';
  bool get isLoss => result == 'L';

  String get scoreLine => '$homeGoals - $awayGoals';
}

/// Parsed GET /players/{id}/profile response.
class PlayerProfileData {
  PlayerProfileData({
    required this.playerId,
    required this.name,
    this.avatarUrl = '',
    this.position = '',
    this.positionType = '',
    this.shirtNo = '',
    required this.xp,
    this.leagues = const [],
    this.years = const [],
    this.matches = const [],
  });

  factory PlayerProfileData.fromJson(
      Map<String, dynamic> d, String playerId) {
    final player = _asMap(d['player']);
    final leagueMaps = _asMaps(d['leagues']);
    // The full timeline (all leagues, incl. archived ones) is the
    // canonical match list; fall back to the per-league match lists.
    var timeline = _asMaps(d['careerTimelineMatches']);
    if (timeline.isEmpty) {
      timeline = leagueMaps
          .expand((l) => _asMaps(l['matches']))
          .toList();
    }
    final matches = timeline
        .map((m) => ProfileMatch.fromJson(m, playerId))
        .where((m) => m.id.isNotEmpty)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return PlayerProfileData(
      playerId: _asString(player['id'], playerId),
      name: _asString(player['name'], 'Player'),
      avatarUrl: _asString(
          player['avatar'] ?? player['profilePicture']),
      position: _asString(player['position']),
      positionType: _asString(player['positionType']),
      shirtNo: _asString(player['shirtNo'] ?? player['shirtNumber']),
      // The backend calls the player's total XP "rating" here.
      xp: _asInt(player['rating'] ?? player['xp']),
      leagues: leagueMaps
          .map((l) => LeagueRef(
                id: _asString(l['id'] ?? l['_id']),
                name: _asString(l['name']),
              ))
          .where((l) => l.id.isNotEmpty)
          .toList(),
      years: (d['years'] is List
              ? (d['years'] as List).map(_asInt).toList()
              : <int>[])
          .where((y) => y > 1900)
          .toList()
        ..sort((a, b) => b.compareTo(a)),
      matches: matches,
    );
  }

  final String playerId;
  final String name;
  final String avatarUrl;
  final String position;
  final String positionType;
  final String shirtNo;
  final int xp;
  final List<LeagueRef> leagues;
  final List<int> years;
  final List<ProfileMatch> matches;

  /// Stats computed from the match timeline, exactly like the website
  /// (web: PlayerStatsRow totals are summed from the player's matches).
  int get appearances => matches.length;
  int get wins => matches.where((m) => m.isWin).length;
  int get draws => matches.where((m) => m.isDraw).length;
  int get losses => matches.where((m) => m.isLoss).length;
  int get goals => matches.fold(0, (s, m) => s + m.goals);
  int get assists => matches.fold(0, (s, m) => s + m.assists);
  int get cleanSheets => matches.fold(0, (s, m) => s + m.cleanSheets);
  int get motmVotes => matches.fold(0, (s, m) => s + m.motmVotes);
  int get totalMatchXp => matches.fold(0, (s, m) => s + m.xpAwarded);
  int get defensiveVotes =>
      matches.where((m) => m.defensivePick).length;
  int get mentalityVotes =>
      matches.where((m) => m.mentalityPick).length;
}

class LeagueRef {
  LeagueRef({required this.id, required this.name});

  final String id;
  final String name;
}

/// `yourStats` block of GET /players/{id}/career-dashboard.
class CareerDashboardData {
  CareerDashboardData({
    this.played = 0,
    this.wins = 0,
    this.draws = 0,
    this.losses = 0,
    this.winRate = 0,
    this.goals = 0,
    this.assists = 0,
    this.cleanSheets = 0,
    this.motmVotes = 0,
    this.impactAvg = 0,
    this.focusSuggestion = '',
  });

  factory CareerDashboardData.fromJson(Map<String, dynamic> d) {
    final s = _asMap(d['yourStats']);
    return CareerDashboardData(
      played: _asInt(s['played'] ?? s['n']),
      wins: _asInt(s['wins']),
      draws: _asInt(s['draws']),
      losses: _asInt(s['losses']),
      winRate: _asInt(s['winRate']),
      goals: _asInt(s['goals']),
      assists: _asInt(s['assists']),
      cleanSheets: _asInt(s['cleanSheets']),
      motmVotes: _asInt(s['motmVotes']),
      impactAvg: _asInt(s['impactAvg']),
      focusSuggestion: _asString(d['focusSuggestion']),
    );
  }

  final int played;
  final int wins;
  final int draws;
  final int losses;
  final int winRate;
  final int goals;
  final int assists;
  final int cleanSheets;
  final int motmVotes;
  final int impactAvg;
  final String focusSuggestion;
}

/// GET /players/{id}/history-records response data.
class HistoryRecords {
  HistoryRecords({
    this.longestWinStreak = 0,
    this.mostGoalsInLeague = 0,
    this.mostMotmInLeague = 0,
    this.longestWinMargin = '',
    this.highestXpInLeague = 0,
  });

  factory HistoryRecords.fromJson(Map<String, dynamic> d) {
    return HistoryRecords(
      longestWinStreak: _asInt(d['longestWinStreak']),
      mostGoalsInLeague: _asInt(d['mostGoalsInLeague']),
      mostMotmInLeague: _asInt(d['mostMotmInLeague']),
      longestWinMargin: _asString(d['longestWinMargin']),
      highestXpInLeague: _asInt(d['highestXpInLeague']),
    );
  }

  final int longestWinStreak;
  final int mostGoalsInLeague;
  final int mostMotmInLeague;
  final String longestWinMargin;
  final int highestXpInLeague;
}

/// GET /players/{id}/trophies response data: trophy id -> count.
class TrophiesData {
  TrophiesData({this.counts = const {}, this.trophies = const {}});

  factory TrophiesData.fromJson(Map<String, dynamic> d) {
    final counts = <String, int>{};
    final rawCounts = _asMap(d['counts']);
    rawCounts.forEach((k, v) => counts[k] = _asInt(v));
    final trophies = <String, List<Map<String, dynamic>>>{};
    final rawTrophies = _asMap(d['trophies']);
    rawTrophies.forEach((k, v) => trophies[k] = _asMaps(v));
    return TrophiesData(counts: counts, trophies: trophies);
  }

  final Map<String, int> counts;
  final Map<String, List<Map<String, dynamic>>> trophies;

  int get total => counts.values.fold(0, (s, v) => s + v);
}

/// One league from GET /leagues/user-leagues, with its seasons.
class UserLeagueInfo {
  UserLeagueInfo({
    required this.league,
    this.seasons = const [],
  });

  factory UserLeagueInfo.fromJson(Map<String, dynamic> m) {
    final league = League.fromJson(m);
    final computed = _asMap(m['computedStatus']);
    final seasonMaps = _asMaps(
        computed['seasons'] ?? m['seasons']);
    final seasons = seasonMaps
        .map((s) => LeagueSeason(
              id: _asString(s['seasonId'] ?? s['id']),
              number: _asInt(
                  s['seasonNumber'] ?? s['number']),
              name: _asString(
                  s['seasonName'] ?? s['name']),
            ))
        .where((s) => s.id.isNotEmpty)
        .toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    return UserLeagueInfo(league: league, seasons: seasons);
  }

  final League league;
  final List<LeagueSeason> seasons;
}

class LeagueSeason {
  LeagueSeason({required this.id, required this.number, this.name = ''});

  final String id;
  final int number;
  final String name;

  String get label =>
      name.isNotEmpty ? name : 'Season $number';
}

Future<PlayerProfileData> fetchPlayerProfile(ApiClient api,
    String playerId, {
    String leagueId = 'all',
    String year = 'all',
  }) async {
  final data = await api.get('/players/$playerId/profile',
      query: {'leagueId': leagueId, 'year': year});
  final d = _asMap(_asMap(data)['data']);
  return PlayerProfileData.fromJson(d, playerId);
}

Future<CareerDashboardData?> fetchCareerDashboard(ApiClient api,
    String playerId, {
    String leagueId = 'all',
    String year = 'all',
    String seasonId = 'all',
  }) async {
  final data = await api.get('/players/$playerId/career-dashboard',
      query: {
        'leagueId': leagueId,
        'year': year,
        'seasonId': seasonId,
      });
  final d = _asMap(_asMap(data)['data']);
  if (d.isEmpty) return null;
  return CareerDashboardData.fromJson(d);
}

Future<HistoryRecords?> fetchHistoryRecords(ApiClient api,
    String playerId) async {
  final data =
      await api.get('/players/$playerId/history-records');
  final d = _asMap(_asMap(data)['data']);
  if (d.isEmpty) return null;
  return HistoryRecords.fromJson(d);
}

Future<TrophiesData?> fetchTrophies(ApiClient api, String playerId) async {
  final data = await api.get('/players/$playerId/trophies');
  final d = _asMap(_asMap(data)['data']);
  if (d.isEmpty) return null;
  return TrophiesData.fromJson(d);
}

Future<List<UserLeagueInfo>> fetchUserLeagues(ApiClient api) async {
  final data = await api.get('/leagues/user-leagues');
  final list = _asMaps(_asMap(data)['leagues']);
  return list.map(UserLeagueInfo.fromJson).toList();
}

Future<List<User>> fetchPlayersByLeague(ApiClient api, String leagueId,
    {String? seasonId}) async {
  final query = <String, dynamic>{'leagueId': leagueId};
  if (seasonId != null && seasonId.isNotEmpty && seasonId != 'all') {
    query['seasonId'] = seasonId;
  }
  final data = await api.get('/players/by-league', query: query);
  final list = _asMaps(_asMap(data)['players']);
  return list.map(User.fromJson).toList();
}
