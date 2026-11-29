import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../services/audio_service.dart';
import '../../models/badge_defs.dart';
import '../../models/student.dart';
import '../../providers/auth_provider.dart';
import '../../providers/badge_provider.dart';
import '../../providers/game_provider.dart';
import '../../providers/progress_provider.dart';
import '../../providers/unlock_all_provider.dart';
import '../../widgets/living_backdrop.dart';
import '../../widgets/menu_chip.dart';
import '../../widgets/menu_top_bar.dart';
import '../../widgets/pixel_icon.dart';
import '../home/character_selection_screen.dart';
import '../home/era_selection_screen.dart';
import 'codex_screen.dart';
import '../../core/app_language.dart';

/// The student's own page: their hero standing idle in a warm light, their name,
/// the two totals (points and coins) as round chips, a number, a thin bar and
/// "n/10" for each of the six eras (a star when finished, a lock when not yet
/// open), the power-ups they carry, and three tiles: the Kodeks, the badges and the
/// shop. The era titles are on the era screen; here an era is its number.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  /// Below this width the hero sits above the journey, not beside it.
  static const double twoColumnMinWidth = 520;

  static const Key codexKey = Key('profile_codex');
  static const Key badgesKey = Key('profile_badges');
  static const Key badgesNewKey = Key('profile_badges_new');
  static const Key shopKey = Key('profile_open_shop');
  static const Key heroKey = Key('profile_hero');
  static const Key scoreKey = Key('profile_score');
  static const Key coinsKey = Key('profile_coins');
  static Key eraKey(String eraId) => ValueKey('profile_era_$eraId');
  static Key barKey(String eraId) => ValueKey('profile_bar_$eraId');
  static Key countKey(String eraId) => ValueKey('profile_count_$eraId');
  static Key powerKey(String name) => ValueKey('profile_power_$name');

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    // The lobby music: it keeps playing from one menu to the next and stops when a level starts.
    Future<void>.microtask(() => AudioService().playLobbyBgm());
    // Reached from character select now, which does not load progress.
    Future.microtask(() {
      ref.read(progressProvider.notifier).loadProgress();
      // The score changes on the server after every level.
      ref.read(authProvider.notifier).refreshProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    final student = ref.watch(authProvider).student;
    final game = ref.watch(gameProvider);
    final characterId = game.selectedCharacterId;
    return Scaffold(
      backgroundColor: AppColors.background,
      // Wide or narrow by the room this page really has, not by the phone's width.
      body: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= ProfileScreen.twoColumnMinWidth;
        return _page(context, student, game, characterId, wide);
      }),
    );
  }

  Widget _page(BuildContext context, Student? student, GameState game,
      String characterId, bool wide) {
    final identity = _Identity(
      characterId: characterId,
      name: student?.name ?? 'Student',
      classCode: student?.classCode ?? '',
      username: student?.username ?? '',
      score: student?.score ?? 0,
      coins: game.coins,
      compact: !wide,
    );
    final journey =
        _Journey(gradeLevel: student?.gradeLevel ?? 'grade5', narrow: !wide);

    return Stack(
      children: [
        Positioned.fill(
          child: LivingBackdrop(
            color: characterColor(characterId),
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              MenuTopBar(
                title: 'PROFILE',
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go('/era-selection'),
                // Profile hides its own chip; Settings stays right-most.
                actions: [
                  MenuChip(
                    icon: PixelGlyph.gear,
                    tooltip: 'Settings',
                    onTap: () => context.push('/settings'),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 190, child: identity),
                            const SizedBox(width: 18),
                            Expanded(child: journey),
                          ],
                        )
                      : Column(children: [
                          identity,
                          const SizedBox(height: 14),
                          journey
                        ]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 1240 -> "1,240".
String _grouped(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// The hero, the name, and the two totals.
class _Identity extends StatelessWidget {
  final String characterId;
  final String name;
  final String classCode;
  final String username;
  final int score;
  final int coins;
  final bool compact;

  const _Identity({
    required this.characterId,
    required this.name,
    required this.classCode,
    required this.username,
    required this.score,
    required this.coins,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _IdleHero(characterId: characterId, height: compact ? 110 : 140),
        const SizedBox(height: 8),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            height: 1.2,
          ),
        ),
        // Where a student finds the username again, to sign in on another phone.
        if (username.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            username,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
                fontSize: 11, color: const Color(0xFFCDBA94)),
          ),
        ],
        if (classCode.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2), width: 2),
            ),
            child: Text(
              classCode,
              // The phone's own monospace face: no download, and still fixed width.
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
                color: Colors.white,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            _Chip(
              key: ProfileScreen.scoreKey,
              icon: Image.asset('assets/ui/star_full.png',
                  width: 16, height: 16, filterQuality: FilterQuality.none),
              text: _grouped(score),
            ),
            _Chip(
              key: ProfileScreen.coinsKey,
              icon: Image.asset('assets/collectibles/coin.png',
                  width: 16, height: 16, filterQuality: FilterQuality.none),
              text: _grouped(coins),
            ),
          ],
        ),
      ],
    );
  }
}

/// A round chip: a small icon and one number.
class _Chip extends StatelessWidget {
  final Widget icon;
  final String text;
  const _Chip({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.2), width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 6),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 14,
              height: 1.2,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// The six eras with their progress, the power-ups carried, and the two tiles.
class _Journey extends ConsumerWidget {
  final String gradeLevel;

  /// A narrow screen: one column of eras and one tile under the other.
  final bool narrow;

  const _Journey({required this.gradeLevel, required this.narrow});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched so the rows redraw when progress finishes loading.
    ref.watch(progressProvider);
    final progress = ref.read(progressProvider.notifier);
    final unlockAll = ref.watch(unlockAllProvider);
    final gradeIds = allEras
        .where((e) => 'grade${e.grade}' == gradeLevel)
        .map((e) => e.id)
        .toList();

    final rows = [
      for (final era in allEras)
        _EraRow(
          era: era,
          number: eraNumberFor(era.id),
          done: progress.getEraProgress(era.id).levelsCompleted,
          completed: progress.getEraProgress(era.id).isCompleted,
          locked: !unlockAll &&
              !(gradeIds.contains(era.id) &&
                  progress.isEraUnlocked(era.id, gradeIds)),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (narrow)
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            rows[i],
          ]
        else
          for (var i = 0; i < rows.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: rows[i]),
                const SizedBox(width: 18),
                Expanded(child: rows[i + 1]),
              ],
            ),
          ],
        const SizedBox(height: 14),
        const _PowerUps(),
        const SizedBox(height: 12),
        if (narrow) ...const [
          _Kodeks(),
          SizedBox(height: 10),
          _BadgesTile(),
          SizedBox(height: 10),
          _ShopTile(),
        ] else
          const Row(
            children: [
              Expanded(child: _Kodeks()),
              SizedBox(width: 10),
              Expanded(child: _BadgesTile()),
              SizedBox(width: 10),
              Expanded(child: _ShopTile()),
            ],
          ),
      ],
    );
  }
}

/// One era: its number in its colour, a thin bar and "n/10", and a star when
/// finished or a lock when not yet open.
class _EraRow extends StatelessWidget {
  final EraData era;
  final int number;
  final int done;
  final bool completed;
  final bool locked;

  const _EraRow({
    required this.era,
    required this.number,
    required this.done,
    required this.completed,
    required this.locked,
  });

  @override
  Widget build(BuildContext context) {
    final levels = era.levels.length;
    final filled = completed ? levels : done.clamp(0, levels);
    return Semantics(
      label: locked
          ? '${era.name}, naka-lock'
          : completed
              ? '${era.name}, tapos'
              : '${era.name}, $filled sa $levels',
      child: ExcludeSemantics(
        child: Opacity(
          opacity: locked ? 0.45 : 1,
          child: Row(
            key: ProfileScreen.eraKey(era.id),
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: eraCardColor(era.id),
                  border: Border.all(color: AppColors.primaryDark, width: 2),
                ),
                child: Text(
                  '$number',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    height: 1.1,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  key: ProfileScreen.barKey(era.id),
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A2E52),
                    borderRadius: BorderRadius.circular(5),
                    border:
                        Border.all(color: const Color(0xFF1B1230), width: 2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: levels == 0 ? 0 : filled / levels,
                    heightFactor: 1,
                    child: ColoredBox(
                      color: completed
                          ? AppColors.accent
                          : const Color(0xFFE0A52B),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 44,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    // A shut era that was never started has nothing to count yet.
                    locked && filled == 0 ? '' : '$filled/$levels',
                    key: ProfileScreen.countKey(era.id),
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFFC9BEDB),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 16,
                child: completed
                    ? Image.asset('assets/ui/star_full.png',
                        width: 16,
                        height: 16,
                        filterQuality: FilterQuality.none)
                    : locked
                        ? Image.asset('assets/ui/lock_icon.png',
                            width: 16,
                            height: 16,
                            filterQuality: FilterQuality.none)
                        : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The power-ups the student carries: a picture and a count each. They are the
/// phone's own wallet (GameNotifier); buying happens in the shop.
class _PowerUps extends ConsumerWidget {
  const _PowerUps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(gameProvider).powerUps;
    Widget item(String name, String asset, int n) => _Chip(
          key: ProfileScreen.powerKey(name),
          icon: Image.asset(asset,
              width: 22, height: 22, filterQuality: FilterQuality.none),
          text: '×$n',
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        item('fiftyFifty', 'assets/powerups/fifty_fifty.png', p.fiftyFifty),
        item('shield', 'assets/powerups/shield.png', p.shield),
        item('timeFreeze', 'assets/powerups/time_freeze.png', p.timeFreeze),
      ],
    );
  }
}

/// A wooden tile with an icon on the left and a label with a line under it (or no line). A
/// [tag] is a small red label on its corner ("BAGO 3").
class _Tile extends StatelessWidget {
  final Widget icon;
  final String label;
  final String? subtitle;
  final String? tag;
  final Key? tagKey;
  final String semantics;
  final VoidCallback onTap;

  const _Tile({
    super.key,
    required this.icon,
    required this.label,
    required this.semantics,
    required this.onTap,
    this.subtitle,
    this.tag,
    this.tagKey,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.primary,
                border: Border.all(color: AppColors.primaryDark, width: 3),
                borderRadius: BorderRadius.circular(6),
                boxShadow: const [
                  BoxShadow(color: AppColors.primaryDark, offset: Offset(0, 3))
                ],
              ),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 10),
                  Expanded(
                    // A long label shrinks a little rather than wrapping.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.accent,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                height: 1.3,
                                color: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const PixelIcon(PixelGlyph.chevron,
                      size: 16, color: AppColors.accent),
                ],
              ),
            ),
            if (tag != null)
              Positioned(
                top: -7,
                right: 10,
                child: Container(
                  key: tagKey,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.danger,
                    borderRadius: BorderRadius.circular(3),
                    border:
                        Border.all(color: AppColors.primaryDark, width: 1.5),
                  ),
                  child: Text(
                    tag!,
                    style: GoogleFonts.poppins(
                      fontSize: 9,
                      height: 1.3,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The way to the shelf of badges: how many are held, and BAGO with the count of the
/// ones not looked at yet.
class _BadgesTile extends ConsumerWidget {
  const _BadgesTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badges = ref.watch(badgeProvider);
    return _Tile(
      key: ProfileScreen.badgesKey,
      icon:
          const PixelIcon(PixelGlyph.trophy, size: 26, color: AppColors.accent),
      label: T('MGA BADGE'),
      subtitle: TF('{n} ng {total} badge', {'n': badges.earnedCount, 'total': allBadgeSteps.length}),
      tag: badges.unseenCount > 0 ? TF('BAGO {n}', {'n': badges.unseenCount}) : null,
      tagKey: ProfileScreen.badgesNewKey,
      semantics: badges.unseenCount > 0
          ? TF('Buksan ang mga badge, {n} bago', {'n': badges.unseenCount})
          : 'Buksan ang mga badge',
      onTap: () => context.push('/badges'),
    );
  }
}

/// The way to the shop.
class _ShopTile extends StatelessWidget {
  const _ShopTile();

  @override
  Widget build(BuildContext context) {
    return _Tile(
      key: ProfileScreen.shopKey,
      icon: const PixelIcon(PixelGlyph.cart, size: 26, color: AppColors.accent),
      label: T('TINDAHAN'),
      semantics: T('Buksan ang Tindahan'),
      onTap: () => context.push('/shop'),
    );
  }
}

/// Claimed artifacts (GAMEPLAY-V2.md Section 6). Opens its own screen rather
/// than inlining a grid here, since the collection grows past what fits.
class _Kodeks extends StatelessWidget {
  const _Kodeks();

  @override
  Widget build(BuildContext context) {
    return _Tile(
      key: ProfileScreen.codexKey,
      icon: Image.asset('assets/collectibles/artifact_1.png',
          width: 26, height: 26, filterQuality: FilterQuality.none),
      label: T('KODEKS'),
      // Of the 60 artifacts (ten in each era): the pictures claimed so far.
      subtitle: TF('{n} ng 60 artifact', {'n': codexClaimedTotal()}),
      semantics: T('Buksan ang Codex'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CodexScreen()),
      ),
    );
  }
}

/// The hero standing idle (the picture is a padded canvas with the feet at the
/// bottom middle) in a warm light. It breathes slowly, unless the phone removes
/// animations.
class _IdleHero extends StatelessWidget {
  final String characterId;
  final double height;
  const _IdleHero({required this.characterId, required this.height});

  @override
  Widget build(BuildContext context) {
    final glow = height * 1.3;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // The warm light.
          Positioned.fill(
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Container(
                width: glow,
                height: glow,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.accent.withValues(alpha: 0.4),
                      AppColors.accent.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.66],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: OverflowBox(
              alignment: Alignment.bottomCenter,
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: height,
              child: Bob(
                height: 4,
                child: Image.asset(
                  'assets/characters/${characterId}_idle.png',
                  key: ProfileScreen.heroKey,
                  height: height,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  filterQuality: FilterQuality.none,
                  errorBuilder: (_, __, ___) => SizedBox(height: height),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
