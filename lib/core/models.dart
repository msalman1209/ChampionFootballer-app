/// Data models mirroring the Champion Footballer backend responses
/// (ChampionFootballer-server). Parsing is defensive: the API sometimes
/// returns `id` vs `_id`, camelCase vs snake_case, and numbers as
/// strings, so every accessor tolerates those variants.

int _asInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is double) return v.toInt();
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? fallback;
}

double _asDouble(dynamic v, [double fallback = 0]) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? fallback;
}

String _asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
}

String _idOf(Map<String, dynamic> m) =>
    _asString(m['id'] ?? m['_id'] ?? m['userId'] ?? m['playerId']);

List<Map<String, dynamic>> _asMaps(dynamic v) {
  if (v is List) {
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

class User {
  User({
    required this.id,
    this.firstName = '',
    this.lastName = '',
    this.email = '',
    this.xp = 0,
    this.avatarUrl = '',
    this.position = '',
    this.positionType = '',
    this.country = '',
    this.phone = '',
    this.role = '',
  });

  factory User.fromJson(Map<String, dynamic> m) {
    final name = _asString(m['name']);
    final nameParts = name.split(' ');
    return User(
      id: _idOf(m),
      firstName: _asString(m['firstName'] ?? m['first_name'] ?? (nameParts.isNotEmpty ? nameParts.first : '')),
      lastName: _asString(m['lastName'] ?? m['last_name'] ?? (nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '')),
      email: _asString(m['email']),
      xp: _asInt(m['xp'] ?? m['totalXp'] ?? m['totalXP']),
      avatarUrl: _asString(m['avatar'] ?? m['profilePicture'] ?? m['profile_picture'] ?? m['image'] ?? m['photoUrl']),
      position: _asString(m['position']),
      positionType: _asString(m['positionType'] ?? m['position_type']),
      country: _asString(m['country']),
      phone: _asString(m['phone']),
      role: _asString(m['role']),
    );
  }

  final String id;
  final String firstName;
  final String lastName;
  final String email;
  final int xp;
  final String avatarUrl;
  final String position;
  final String positionType;
  final String country;
  final String phone;
  final String role;

  String get fullName => '$firstName $lastName'.trim();
  String get initials {
    final a = firstName.isNotEmpty ? firstName[0] : '';
    final b = lastName.isNotEmpty ? lastName[0] : '';
    final v = '$a$b'.toUpperCase();
    return v.isEmpty ? '?' : v;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'xp': xp,
        'profilePicture': avatarUrl,
        'position': position,
        'positionType': positionType,
        'country': country,
        'phone': phone,
        'role': role,
      };
}

class League {
  League({
    required this.id,
    this.name = '',
    this.season = '',
    this.year,
    this.members = const [],
    this.memberCount = 0,
    this.createdAt = '',
    this.adminId = '',
    this.inviteCode = '',
  });

  factory League.fromJson(Map<String, dynamic> m) {
    final members = _asMaps(m['members'] ?? m['players']);
    return League(
      id: _idOf(m),
      name: _asString(m['name'] ?? m['leagueName']),
      season: _asString(m['season'] ?? m['seasonName']),
      year: m['year'] == null ? null : _asInt(m['year']),
      members: members.map(User.fromJson).toList(),
      memberCount: _asInt(m['memberCount'] ?? m['membersCount'] ?? (members.isNotEmpty ? members.length : 0)),
      createdAt: _asString(m['createdAt'] ?? m['created_at']),
      adminId: _asString(m['adminId'] ?? m['admin_id'] ?? m['createdBy']),
      inviteCode: _asString(m['inviteCode'] ?? m['code']),
    );
  }

  final String id;
  final String name;
  final String season;
  final int? year;
  final List<User> members;
  final int memberCount;
  final String createdAt;
  final String adminId;
  final String inviteCode;
}

/// One entry of the player-career XP chart (web: PERFORMANCE tab).
/// The website groups XP by date; each point is one match day.
class CareerPoint {
  CareerPoint({
    required this.date,
    this.matchXp = 0,
    this.achievementXp = 0,
    this.matches = 0,
    this.label = '',
  });

  factory CareerPoint.fromJson(Map<String, dynamic> m) {
    return CareerPoint(
      date: _asString(m['date'] ?? m['matchDate'] ?? m['day']),
      matchXp: _asInt(m['matchXp'] ?? m['xp'] ?? m['totalXp']),
      achievementXp: _asInt(m['achievementXp']),
      matches: _asInt(m['matches'] ?? m['matchCount'] ?? 1),
      label: _asString(m['label']),
    );
  }

  final String date;
  final int matchXp;
  final int achievementXp;
  final int matches;
  final String label;

  int get totalXp => matchXp + achievementXp;
}

class PlayerStats {
  PlayerStats({
    this.totalXp = 0,
    this.matchXp = 0,
    this.achievementXp = 0,
    this.matches = 0,
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
    this.goals = 0,
    this.assists = 0,
    this.cleanSheets = 0,
    this.motmVotes = 0,
    this.career = const [],
    this.achievementBreakdown = const [],
  });

  factory PlayerStats.fromJson(Map<String, dynamic> m) {
    return PlayerStats(
      totalXp: _asInt(m['totalXp'] ?? m['totalXP'] ?? m['xp']),
      matchXp: _asInt(m['matchXp']),
      achievementXp: _asInt(m['achievementXp']),
      matches: _asInt(m['matches'] ?? m['matchesPlayed'] ?? m['totalMatches']),
      wins: _asInt(m['wins']),
      losses: _asInt(m['losses']),
      draws: _asInt(m['draws']),
      goals: _asInt(m['goals'] ?? m['totalGoals']),
      assists: _asInt(m['assists'] ?? m['totalAssists']),
      cleanSheets: _asInt(m['cleanSheets'] ?? m['clean_sheets']),
      motmVotes: _asInt(m['motmVotes'] ?? m['motm'] ?? m['manOfTheMatchVotes']),
      career: _asMaps(m['career'] ?? m['xpByDate'] ?? m['chart'] ?? m['history'])
          .map(CareerPoint.fromJson)
          .toList(),
      achievementBreakdown:
          _asMaps(m['achievementXpBreakdown'] ?? m['achievements']),
    );
  }

  final int totalXp;
  final int matchXp;
  final int achievementXp;
  final int matches;
  final int wins;
  final int losses;
  final int draws;
  final int goals;
  final int assists;
  final int cleanSheets;
  final int motmVotes;
  final List<CareerPoint> career;
  final List<Map<String, dynamic>> achievementBreakdown;
}

class MatchTeam {
  MatchTeam({this.name = '', this.score, this.players = const []});

  factory MatchTeam.fromJson(Map<String, dynamic> m) {
    return MatchTeam(
      name: _asString(m['name'] ?? m['teamName']),
      score: m['score'] == null && m['goals'] == null
          ? null
          : _asInt(m['score'] ?? m['goals']),
      players: _asMaps(m['players']).map(User.fromJson).toList(),
    );
  }

  final String name;
  final int? score;
  final List<User> players;
}

class Match {
  Match({
    required this.id,
    this.leagueId = '',
    this.leagueName = '',
    this.date = '',
    this.status = '',
    this.home = '',
    this.away = '',
    this.homeScore,
    this.awayScore,
    this.homeTeam,
    this.awayTeam,
  });

  factory Match.fromJson(Map<String, dynamic> m) {
    final home = m['homeTeam'];
    final away = m['awayTeam'];
    return Match(
      id: _idOf(m),
      leagueId: _asString(m['leagueId'] ?? m['league_id'] ?? (m['league'] is Map ? (m['league'] as Map)['id'] : '')),
      leagueName: _asString(m['leagueName'] ?? (m['league'] is Map ? (m['league'] as Map)['name'] : '')),
      date: _asString(m['date'] ?? m['matchDate'] ?? m['scheduledAt'] ?? m['createdAt']),
      status: _asString(m['status']),
      home: home is Map ? _asString((home as Map)['name']) : _asString(m['homeTeam'] ?? m['home']),
      away: away is Map ? _asString((away as Map)['name']) : _asString(m['awayTeam'] ?? m['away']),
      homeScore: m['homeScore'] == null ? null : _asInt(m['homeScore']),
      awayScore: m['awayScore'] == null ? null : _asInt(m['awayScore']),
      homeTeam: home is Map ? MatchTeam.fromJson(Map<String, dynamic>.from(home as Map)) : null,
      awayTeam: away is Map ? MatchTeam.fromJson(Map<String, dynamic>.from(away as Map)) : null,
    );
  }

  final String id;
  final String leagueId;
  final String leagueName;
  final String date;
  final String status;
  final String home;
  final String away;
  final int? homeScore;
  final int? awayScore;
  final MatchTeam? homeTeam;
  final MatchTeam? awayTeam;

  String get scoreLine =>
      homeScore != null && awayScore != null ? '$homeScore - $awayScore' : 'vs';
}

/// A reward / achievement badge (Rewards + Trophy Room pages).
class Badge {
  Badge({
    required this.id,
    this.title = '',
    this.description = '',
    this.xp = 0,
    this.count = 0,
    this.unlocked = false,
    this.progressText = '',
    this.color = '',
  });

  factory Badge.fromJson(Map<String, dynamic> m) {
    return Badge(
      id: _asString(m['id'] ?? m['_id'] ?? m['badgeId']),
      title: _asString(m['title'] ?? m['name']),
      description: _asString(m['description'] ?? m['content']),
      xp: _asInt(m['xp']),
      count: _asInt(m['count']),
      unlocked: m['unlocked'] == true,
      progressText: _asString(m['progressText']),
      color: _asString(m['color']),
    );
  }

  final String id;
  final String title;
  final String description;
  final int xp;
  final int count;
  final bool unlocked;
  final String progressText;
  final String color;

  int get totalXpEarned => count * xp;
}

/// One row of the world ranking / leaderboard.
class RankedPlayer {
  RankedPlayer({
    required this.user,
    this.rank = 0,
    this.xp = 0,
    this.averageXp = 0,
    this.matches = 0,
  });

  factory RankedPlayer.fromJson(Map<String, dynamic> m, [int index = 0]) {
    final userMap = m['user'] is Map
        ? Map<String, dynamic>.from(m['user'] as Map)
        : m;
    return RankedPlayer(
      user: User.fromJson(userMap),
      rank: _asInt(m['rank'] ?? m['position'] ?? index + 1),
      xp: _asInt(m['xp'] ?? m['totalXp'] ?? m['totalXP']),
      averageXp: _asDouble(m['averageXp'] ?? m['avgXp'] ?? m['avg']),
      matches: _asInt(m['matches']),
    );
  }

  final User user;
  final int rank;
  final int xp;
  final double averageXp;
  final int matches;
}

/// XP tier (web: src/Components/XPStarMilestoneCard.tsx XP_TIERS).
class XpTier {
  const XpTier(this.level, this.title, this.minXp, this.maxXp, this.cardColor,
      this.starColor);

  final int level;
  final String title;
  final int minXp;
  final int maxXp;
  final String cardColor;
  final String starColor;

  static const List<XpTier> tiers = [
    XpTier(1, 'Rookie', 0, 500, '#B0B0B0', '#7A7A7A'),
    XpTier(2, 'Rising Star', 500, 2500, '#4AA3FF', '#1F6FBF'),
    XpTier(3, 'Baller', 2500, 5000, '#00A86B', '#007C4E'),
    XpTier(4, 'Pro', 5000, 15000, '#9B59B6', '#6F2E8A'),
    XpTier(5, 'Elite', 15000, 25000, '#3448FF', '#1D2DB5'),
    XpTier(6, 'Champion Footballer', 25000, 50000, '#E74C3C', '#A8281C'),
    XpTier(7, 'GOAT', 50000, 1 << 62, '#F1C40F', '#A67C00'),
  ];

  static XpTier of(int xp) {
    for (final t in tiers) {
      if (xp >= t.minXp && xp < t.maxXp) return t;
    }
    return tiers.first;
  }
}
