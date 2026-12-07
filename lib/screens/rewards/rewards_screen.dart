import 'package:flutter/material.dart' hide Badge;
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/auth.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Rewards page — mirrors the website (web: src/app/rewards/page.tsx).
///
/// Badges come from the live API:
///   POST /users/me/achievements/award  (persist achievements, returns totalXP)
///   GET  /users/me/achievements        { success, totalXP, badges: [...] }
/// The server badges are merged over the nine client badge definitions
/// (same merge as the website's `mergeBadges`): server count / xp /
/// unlocked / progressText win, client title / description are the fallback.
///
/// Medal design (latest fix on the website): the red XP circle covers the
/// whole medal area — a big red circle with the XP number in gold in the
/// centre, gold border, flanked by gold stars. No small circle on a
/// yellow square.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

/// The red XP medal: a circle filled with [AppColors.red] (grey when
/// locked), gold border, big gold XP number in the centre. Reused by the
/// Trophy Room achievements section.
class RewardMedal extends StatelessWidget {
  const RewardMedal({
    super.key,
    required this.xp,
    this.unlocked = true,
    this.size = 72,
    this.backgroundColor,
    this.textColor,
  });

  final int xp;
  final bool unlocked;
  final double size;
  final Color? backgroundColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (unlocked ? AppColors.red : const Color(0xFF4A4A4A));
    final fg = textColor ?? (unlocked ? AppColors.gold : AppColors.textMuted);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: Border.all(
          color: unlocked ? AppColors.goldBorder : const Color(0xFF777777),
          width: size >= 96 ? 2 : 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(0, 0, 0, 0.4),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        '$xp',
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.32,
          height: 1,
          color: fg,
        ),
      ),
    );
  }
}

/// Client-side badge definitions (website: `computeBadges` in
/// src/app/rewards/page.tsx). Server data overrides count / xp /
/// unlocked / progressText.
const List<Map<String, dynamic>> _kBadgeMetas = [
  {
    'id': 'scoring_10_consecutive',
    'title': 'Goal Rush',
    'description': 'Scoring in 5 consecutive matches in a single season',
    'xp': 100,
  },
  {
    'id': 'assist_10_consecutive',
    'title': 'Pure Magic',
    'description': 'Assist in 5 consecutive matches in a single season',
    'xp': 100,
  },
  {
    'id': 'hat_trick_3_matches',
    'title': 'Triple Treat',
    'description':
        'Score 3 hat-tricks within 3 matches in a single season (every 3 goals in a match count as a hat-trick)',
    'xp': 150,
  },
  {
    'id': 'captain_5_wins',
    'title': 'Leader of Legends',
    'description': 'Winning as a captain in 3 matches in a single season',
    'xp': 200,
  },
  {
    'id': 'captain_performance_3',
    'title': 'The X-Factor',
    'description':
        'Being voted +Mentality player or Defensive Impact 5 matches in a single season',
    'xp': 200,
  },
  {
    'id': 'motm_4_consecutive',
    'title': 'Spotlight Star',
    'description':
        'Winning Man of the Match award 3 times (not votes) in a single season',
    'xp': 250,
  },
  {
    'id': 'clean_sheet_5_wins',
    'title': 'Finders Keepers',
    'description': 'Keeping 3 clean sheets as a team in a single season',
    'xp': 300,
  },
  {
    'id': 'top_spot_10_matches',
    'title': 'Iron Will',
    'description': 'Playing 90% of matches in a single season',
    'xp': 400,
  },
  {
    'id': 'consecutive_10_victories',
    'title': 'Win Streak X',
    'description': 'Winning in 10 consecutive matches in a single season',
    'xp': 500,
  },
];

class _RewardsScreenState extends State<RewardsScreen> {
  bool _loading = true;
  String? _error;
  List<Badge> _badges = const [];
  String _filter = 'all';
  int _totalXp = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Persist achievements first (website does the same), ignore failures.
      try {
        final award = await api.post('/users/me/achievements/award');
        if (award is Map && award['totalXP'] is num) {
          _totalXp = (award['totalXP'] as num).toInt();
        }
      } catch (_) {
        // Non-fatal: the GET below still works.
      }
      final data = await api.get('/users/me/achievements');
      final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
      if (map['totalXP'] is num) {
        _totalXp = (map['totalXP'] as num).toInt();
      }
      final serverBadges = <String, Badge>{};
      final rawBadges = map['badges'];
      if (rawBadges is List) {
        for (final entry in rawBadges) {
          if (entry is Map) {
            final b = Badge.fromJson(Map<String, dynamic>.from(entry));
            serverBadges[b.id] = b;
          }
        }
      }
      // Merge server values over the client definitions.
      final merged = _kBadgeMetas.map((meta) {
        final id = meta['id'] as String;
        final server = serverBadges[id];
        return Badge(
          id: id,
          title: meta['title'] as String,
          description: meta['description'] as String,
          xp: server != null && server.xp > 0 ? server.xp : meta['xp'] as int,
          count: server?.count ?? 0,
          unlocked: server?.unlocked ?? false,
          progressText: server != null && server.progressText.isNotEmpty
              ? server.progressText
              : '',
        );
      }).toList();
      // Any server-only badges (e.g. future ones) are appended as-is.
      for (final entry in serverBadges.entries) {
        if (!_kBadgeMetas.any((m) => m['id'] == entry.key)) {
          merged.add(entry.value);
        }
      }
      if (!mounted) return;
      setState(() {
        _badges = merged;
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

  List<Badge> get _filtered {
    switch (_filter) {
      case 'unlocked':
        return _badges.where((b) => b.unlocked).toList();
      case 'locked':
        return _badges.where((b) => !b.unlocked).toList();
      default:
        return _badges;
    }
  }

  int get _rewardsXp =>
      _badges.fold<int>(0, (sum, b) => sum + b.totalXpEarned);

  void _openDetail(Badge badge) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text(
          badge.title.toUpperCase(),
          style: AppText.cardTitle.copyWith(fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: RewardMedal(
                  xp: badge.xp,
                  unlocked: badge.unlocked,
                  size: 96,
                ),
              ),
              const SizedBox(height: 16),
              const Text('How to earn this reward:', style: AppText.cardTitle),
              const SizedBox(height: 6),
              Text(badge.description, style: AppText.dim),
              const SizedBox(height: 16),
              const Divider(color: AppColors.border),
              const SizedBox(height: 8),
              Text(
                badge.unlocked
                    ? 'Earned x${badge.count}  |  Total XP: ${badge.totalXpEarned}'
                    : 'Progress: ${badge.progressText.isNotEmpty ? badge.progressText : 'Not yet earned'}',
                style: TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: badge.unlocked
                      ? AppColors.success
                      : AppColors.textDim,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Each reward earns you ${badge.xp} XP and can be achieved multiple times.',
                style: AppText.smallDim,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String key, String label) {
    final selected = _filter == key;
    return ChoiceChip(
      label: Text(
        label,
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
      onSelected: (_) => setState(() => _filter = key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final myXp = auth.user?.xp ?? _totalXp;
    return Scaffold(
      appBar: AppBar(title: const Text('REWARDS')),
      body: _loading
          ? const LoadingView(message: 'Loading rewards...')
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : Column(
                  children: [
                    // XP summary (website header: XP star + total XP).
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          const XpStar(size: 28),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('MY XP: $myXp', style: AppText.cardTitle),
                                Text(
                                  'Rewards XP earned: $_rewardsXp',
                                  style: AppText.smallDim,
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.surface2,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              '${_badges.where((b) => b.unlocked).length}/${_badges.length} UNLOCKED',
                              style: AppText.smallDim.copyWith(
                                color: AppColors.text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Filter tabs: ALL / UNLOCKED / LOCKED.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _filterChip('all', 'ALL'),
                          const SizedBox(width: 8),
                          _filterChip('unlocked', 'UNLOCKED'),
                          const SizedBox(width: 8),
                          _filterChip('locked', 'LOCKED'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _filtered.isEmpty
                          ? EmptyView(
                              message: _filter == 'all'
                                  ? 'No rewards found.'
                                  : 'No ${_filter.toUpperCase()} rewards.',
                              icon: Icons.emoji_events_outlined,
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.all(16),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.68,
                              ),
                              itemCount: _filtered.length,
                              itemBuilder: (context, index) {
                                final badge = _filtered[index];
                                return _BadgeCard(
                                  badge: badge,
                                  onOpen: () => _openDetail(badge),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  const _BadgeCard({required this.badge, required this.onOpen});

  final Badge badge;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final unlocked = badge.unlocked;
    return Opacity(
      opacity: unlocked ? 1 : 0.85,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: unlocked
                ? AppColors.primary.withOpacity(0.45)
                : AppColors.border,
          ),
        ),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  badge.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.cardTitle.copyWith(fontSize: 13.5),
                ),
                // Medal with flanking gold stars (website layout).
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    XpStar(
                      size: 15,
                      color: unlocked
                          ? AppColors.gold
                          : AppColors.textMuted.withOpacity(0.5),
                    ),
                    const SizedBox(width: 2),
                    RewardMedal(
                      xp: badge.xp,
                      unlocked: unlocked,
                      size: 76,
                    ),
                    const SizedBox(width: 2),
                    XpStar(
                      size: 15,
                      color: unlocked
                          ? AppColors.gold
                          : AppColors.textMuted.withOpacity(0.5),
                    ),
                  ],
                ),
                Text(
                  badge.progressText.isNotEmpty
                      ? badge.progressText
                      : (unlocked
                          ? 'Earned x${badge.count}'
                          : 'Complete the challenge to unlock'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.smallDim,
                ),
                if (unlocked)
                  Text(
                    'Earned x${badge.count}  •  ${badge.totalXpEarned} XP',
                    textAlign: TextAlign.center,
                    style: AppText.smallDim.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  Text(
                    'LOCKED',
                    style: AppText.smallDim.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
