import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants.dart';
import '../../game/chrono_game.dart';
import '../../core/combat_constants.dart';
import '../../game/answer_point_handler.dart';
import '../../game/bonus/bonus_session.dart';
import '../../game/cave/cave_session.dart';
import '../../game/quiz_handler.dart';
import '../../game/overlays/gate_locked_overlay.dart';
import '../../game/overlays/hud_overlay.dart';
import '../../game/overlays/question_overlay.dart';
import '../../game/overlays/pause_overlay.dart';
import '../../game/overlays/tour_tip_overlay.dart';
import '../../models/control_scheme.dart';
import '../../models/student.dart' show PowerUps;
import '../../providers/control_scheme_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/badge_provider.dart';
import '../../providers/game_provider.dart';
import '../../services/storage_service.dart';
import '../../utils/book_unlock.dart';
import '../splash/level_splash.dart';
import 'bonus_round_screen.dart';
import 'cave_screen.dart';
import 'level_complete_screen.dart';

class GameScreen extends ConsumerStatefulWidget {
  final String eraId;
  final int level;
  /// The practice room (/practice): no hearts lost, nothing saved or sent.
  final bool practice;
  const GameScreen({
    super.key,
    required this.eraId,
    required this.level,
    this.practice = false,
  });

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  late ChronoGame game;
  late final GameNotifier _hearts = ref.read(gameProvider.notifier);
  late final BadgeNotifier _badges = ref.read(badgeProvider.notifier);

  /// Hearts lost in this attempt, for the Walang Galos badge.
  int _heartsLost = 0;
  // Kept so the post-result refresh still works after this screen is gone.
  late final AuthNotifier _auth = ref.read(authProvider.notifier);

  /// The level splash covers the level while it opens, for at least this long so the
  /// fact can be read.
  static const Duration _minSplash = Duration(milliseconds: 3000);
  final Stopwatch _splashWatch = Stopwatch()..start();
  Timer? _splashTimer;
  bool _splash = true;
  bool _loaded = false;
  bool _pausedForSplash = false;
  late final String _charId = ref.read(gameProvider).selectedCharacterId;

  @override
  void initState() {
    super.initState();
    final gameState = ref.read(gameProvider);

    game = ChronoGame()
      ..practice = widget.practice
      ..currentEra = widget.eraId
      ..currentLevel = widget.level
      ..selectedCharacterId = gameState.selectedCharacterId
      // The level's own copy: what the question card shows. Each use goes to the wallet
      // below at once (it used to share the wallet's object and save only on leaving).
      ..playerPowerUps = PowerUps(
        fiftyFifty: gameState.powerUps.fiftyFifty,
        timeFreeze: gameState.powerUps.timeFreeze,
        shield: gameState.powerUps.shield,
      )
      // A full bar when hearts are free (the testing switch), so an empty
      // pool does not end the level on the first hit.
      ..hearts = _hearts.heartsAreFree
          ? GameConstants.maxHearts
          : gameState.hearts.count
      ..controlScheme = ref.read(controlSchemeProvider)
      // Every level opens with the Kaalaman bar full.
      ..kaalaman = CombatConstants.kaalamanStart;

    // Every heart lost in-level spends from the same persistent pool shown
    // on the menu screens (GAMEPLAY-V2.md section 8 — one shared pool, not
    // a level-local counter).
    game.onHeartLost = () {
      _heartsLost++;
      ref.read(gameProvider.notifier).loseHeart();
    };

    // Every coin goes into the wallet (and is saved on the phone) the moment it is
    // picked up, so a level left from the pause menu, or a closed app, loses none.
    // (The practice room keeps the wallet as it is.)
    game.onCoinCollected = () {
      if (!widget.practice) _hearts.addCoins(1);
    };

    // A heart found in the level goes back into the same pool.
    game.onHeartGained = _hearts.gainHeart;

    // The golden artifact's portal (bonus_handler.dart): the round is its own
    // screen on top of this one, which stays here, held still, until the student is
    // back. The round pays its coins into the wallet itself, once; this only shows it.
    game.bonus.onEnter = (request) {
      if (!mounted) return Future<BonusResult?>.value(null);
      return Navigator.of(context)
          .push<BonusResult>(BonusRoundScreen.route(request));
    };

    // The underground cave (cave_handler.dart): its own screen on top of this one,
    // which stays here, held still, until the student is back up the pipe.
    game.cave.onEnter = (request) {
      if (!mounted) return Future<CaveResult?>.value(null);
      return Navigator.of(context).push<CaveResult>(CaveScreen.route(request));
    };

    // A power-up used leaves the wallet, and is saved, the moment it is used.
    game.onPowerUpUsed = (kind) {
      if (!widget.practice) _hearts.usePowerUp(PowerUpKind.values.byName(kind));
    };
    // One picked up in the boss room (a minion dropped it) goes into the wallet and is saved at once.
    game.onPowerUpGained = (kind) {
      if (!widget.practice) _hearts.addPowerUp(PowerUpKind.values.byName(kind));
    };

    // Hearts stop regenerating while the level is on screen. Deferred a frame:
    // changing a provider is not allowed while the widget tree is building.
    Future<void>.microtask(_hearts.enterLevel);
    // The tour tips of a first level: in the practice room, and in level 1 of the first era.
    if (widget.practice || (widget.eraId == allEras.first.id && widget.level == 1)) {
      game.requestLevelTips();
    }

    // Set callbacks for navigation
    game.onLevelComplete = (score, correct, total, answers) {
      // The practice room saves nothing: back to the hero screen.
      if (widget.practice) {
        context.go('/character-selection');
        return;
      }
      // Save level completion
      final percentage = total > 0 ? (correct / total * 100).round() : 0;
      final stars = percentage >= 90
          ? 3
          : percentage >= 70
              ? 2
              : 1;
      // Read before it is saved: the free power-ups are for the first clear only, so a
      // level played again over and over pays nothing more than coins.
      final firstClear =
          !StorageService.getCompletedLevels(widget.eraId).containsKey(widget.level);
      StorageService.saveLevelCompleted(widget.eraId, widget.level, stars);

      // The gifts, first clear only: a boss beaten gives one of each power-up, and a level
      // with no wrong answer gives one at random (never a Time Freeze in a level with no
      // timer, where it could not be used).
      final isBoss = widget.level == getEraById(widget.eraId).levels.length;
      // Every question of a level has a clock now (the teacher's, or the default), so a Time Freeze
      // can always be used.
      const timed = true;
      final List<PowerUpKind> freeUps = !firstClear
          ? const []
          : isBoss
              ? _hearts.grantAllPowerUps()
              : (answers.isNotEmpty && answers.every((a) => a.isCorrect))
                  ? [_hearts.grantRandomPowerUp(null, timed)]
                  : const [];

      // Navigate, carrying the attempt's real result so the completion
      // screen reports what the player actually scored.
      // Which questions were won, in the order they were first asked (the best try of
      // each), so the completion screen can light the right artifact pictures.
      final wonByQuestion = <String, bool>{};
      for (final a in answers) {
        wonByQuestion[a.questionId] =
            (wonByQuestion[a.questionId] ?? false) || a.isCorrect;
      }
      final result = LevelCompleteResult(
        score: score,
        correct: correct,
        total: total,
        answers: wonByQuestion.values.toList(),
        coins: game.playerCoins,
        powerUps: freeUps,
        // What this attempt earned in badges, with the coin gift already paid.
        badges: _badges.recordLevel(
          eraId: widget.eraId,
          level: widget.level,
          correct: correct,
          total: total,
          healthLost: _heartsLost,
          anyWrong: answers.any((a) => !a.isCorrect),
          falls: game.stats.falls,
          highCoinsTotal: game.stats.highCoinsTotal,
          highCoinsTaken: game.stats.highCoinsTaken,
          bestStreak: game.stats.bestStreak,
          powerUpsUsed: game.stats.powerUpsUsed,
        ),
      );
      if (widget.level == getEraById(widget.eraId).levels.length) {
        // The next era's book comes unchained on the era shelf, once, even if the app is closed
        // before the student gets there.
        final authState = ref.read(authProvider);
        unawaited(BookUnlock.markAfterBoss(
          eraId: widget.eraId,
          gradeLevel: authState.student?.gradeLevel,
          isGuest: authState.isGuest,
          firstClear: firstClear,
        ));
        context.go('/era-complete/${widget.eraId}', extra: result);
      } else {
        context.go(
          '/level-complete/${widget.eraId}/${widget.level}',
          extra: result,
        );
      }
    };

    // The server adds the points, so ask for the new score once it has them.
    game.onResultSubmitted = () => _auth.refreshProfile();

    game.onLevelFailed = () {
      // The pool is already at 0 by the time this fires — every hit that
      // got here already went through onHeartLost above.
      _badges.recordFailed(); // no badge, but it was a day of play
      context.go('/level-failed/${widget.eraId}/${widget.level}');
    };

    _splashTimer =
        Timer.periodic(const Duration(milliseconds: 50), (_) => _checkSplash());
  }

  /// Watches for the level to finish loading. Once it has, the engine is held still
  /// under the splash (a boss timer must not run where nobody can see it), and the
  /// splash goes when it has been up long enough.
  void _checkSplash() {
    if (!mounted || !_splash) return;
    if (!game.isLoaded) return;
    if (!_loaded) {
      _loaded = true;
      game.pauseEngine();
      _pausedForSplash = true;
      setState(() {});
    }
    if (_splashWatch.elapsed >= _minSplash) _hideSplash();
  }

  void _hideSplash() {
    _splashTimer?.cancel();
    if (_pausedForSplash) {
      game.resumeEngine();
      _pausedForSplash = false;
    }
    if (mounted) setState(() => _splash = false);
  }

  /// Leaves the level from the pause menu.
  ///
  /// Navigates from the screen's own context rather than the one Flame
  /// hands the overlay builder: that context belongs to GameWidget, and
  /// guarding it with `context.mounted` meant any moment it wasn't mounted
  /// turned quitting into a silent no-op that left the student in the level
  /// with no way out. This element lives exactly as long as the route does.
  void _quitToLevelSelect() {
    // Cleared first — a frame landing between here and the route teardown
    // could otherwise fire level-complete/failed and navigate over the top
    // of this.
    game.onLevelComplete = null;
    game.onLevelFailed = null;
    if (!mounted) return;
    // Resume before leaving. A paused Flame engine stops stepping its own
    // render loop, so the GameWidget held a frozen frame while the route
    // tore down around it — read on device as "the screen freezes and I have
    // to wait". Nothing can navigate over this any more: both callbacks are
    // already null.
    game.resumeEngine();
    context.go(widget.practice ? '/character-selection' : '/level-select/${widget.eraId}');
  }

  /// Starts this level again from the pause menu. It goes through a blank hop screen
  /// (`/restart/...`) so this screen is torn down first and the new one starts clean:
  /// the same route again would keep this screen, and a replaced one would be built
  /// before this one's music and hearts-clock cleanup ran.
  void _restartLevel() {
    game.onLevelComplete = null;
    game.onLevelFailed = null;
    if (!mounted) return;
    game.resumeEngine();
    context.go(widget.practice ? '/practice' : '/restart/${widget.eraId}/${widget.level}');
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    // The era BGM loops forever once started, and nothing else in the app
    // stops it — without this it would keep playing over the menus after the
    // level is completed, failed or quit.
    //
    // Deliberately unawaited and scheduled off this frame. `stopBgm()` is an
    // async platform-channel call, and on the first level of a session the
    // audio plugin is still initialising, so letting it run inside dispose()
    // stalled the very frame that should have painted the next route — the
    // "freezes on the first try" half of the same playtest report.
    game.leftScreen = true; // nothing may start the music again after this
    final audio = game.audioService;
    Future<void>.microtask(audio.stopBgm);
    // The hearts clock starts again; also deferred, for the same reason.
    Future<void>.microtask(_hearts.exitLevel);
    // A Shield switched on and never needed goes back to the wallet (every use was
    // already taken out and saved when it happened).
    if (game.shieldActive) {
      game.shieldActive = false;
      Future<void>.microtask(_hearts.refundShield);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A student can open Settings from the pause menu and change their
    // controls; the level swaps them in as soon as the choice is made. The
    // engine is paused, so the new buttons appear on the first frame after
    // Ituloy. `isLoaded` guards the brief window before the level has built
    // its input.
    ref.listen<ControlScheme>(controlSchemeProvider, (_, next) {
      if (game.isLoaded) game.gameInput.setScheme(next);
    });

    return Scaffold(
      backgroundColor: Colors.black,
      // No wrapping GestureDetector — jump/attack are now the on-screen
      // HudButtonComponents and movement is the joystick (game_input.dart),
      // both driven through Flame's own gesture handling on GameWidget. A
      // Flutter GestureDetector layered on top of it would compete with
      // those components' TapCallbacks/DragCallbacks for the same touches.
      body: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Pillarbox on windows wider than GameConstants.maxAspectRatio so
              // the scrolling background (which tiles horizontally past its own
              // art's aspect ratio) never shows a visible seam — see that
              // constant's doc comment for the math.
              final maxWidth =
                  constraints.maxHeight * GameConstants.maxAspectRatio;
              final width = constraints.maxWidth < maxWidth
                  ? constraints.maxWidth
                  : maxWidth;
              return Center(
                child: SizedBox(
                  width: width,
                  height: constraints.maxHeight,
                  child: GameWidget(
                    game: game,
                    overlayBuilderMap: {
                      'HudOverlay': (context, game) =>
                          HudOverlayWidget(game: game as ChronoGame),
                      'QuestionOverlay': (context, chronoGame) {
                        final g = chronoGame as ChronoGame;
                        // Artifacts and gates resolve their own way (claim,
                        // charges, retry, crumble); boss questions keep the
                        // original path, which is bound by Section 12's frozen
                        // POST payload.
                        final fromAnswerPoint = g.activeArtifact != null;
                        return QuestionOverlayWidget(
                          game: g,
                          onAnswer: fromAnswerPoint
                              ? g.handleAnswerPointAnswer
                              : g.handleAnswer,
                        );
                      },
                      'TourTip': (context, game) {
                        final g = game as ChronoGame;
                        final tip = g.activeTip;
                        if (tip == null) return const SizedBox.shrink();
                        return TourTipWidget(
                          tip: tip,
                          target: g.activeTipRect,
                          onClose: g.closeTourTip,
                        );
                      },
                      'BossHealthOverlay': (context, game) =>
                          BossHealthOverlayWidget(game: game as ChronoGame),
                      'GateLockedOverlay': (context, game) =>
                          GateLockedOverlayWidget(game: game as ChronoGame),
                      'PauseOverlay': (context, game) => PauseOverlayWidget(
                            game: game as ChronoGame,
                            onQuit: _quitToLevelSelect,
                            onRestart: _restartLevel,
                            // Opens over the paused level; Back returns to the
                            // pause menu, which is still showing underneath.
                            onSettings: () => context.push('/settings'),
                          ),
                    },
                    initialActiveOverlays: const ['HudOverlay'],
                    loadingBuilder: (context) => Container(
                      color: Colors.black,
                      child: const Center(
                        child:
                            CircularProgressIndicator(color: Color(0xFFD4AF37)),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (_splash)
            Positioned.fill(
              child: LevelSplash(
                eraId: widget.eraId,
                level: widget.level,
                charId: _charId,
                ready: _loaded,
                onSkip: _hideSplash,
              ),
            ),
        ],
      ),
    );
  }
}
