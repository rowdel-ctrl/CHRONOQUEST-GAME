import 'dart:async' show unawaited;
import 'dart:ui' show PlatformDispatcher;

import 'package:flame/game.dart';
import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import '../core/combat_constants.dart';
import '../core/constants.dart';
import '../data/question_pool.dart';
import '../models/control_scheme.dart';
import '../models/level.dart';
import '../models/question.dart';
import '../models/quiz_result.dart';
import '../models/student.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/storage_service.dart';
import '../core/app_language.dart';
import 'overlays/tour_keys.dart';
import 'overlays/tour_tip_overlay.dart';
import '../widgets/menu_tour.dart' show findRenderBoxByKey;
import '../screens/home/era_selection_screen.dart' show eraCardColor;
import 'answer_point_handler.dart';
import 'art_scale.dart';
import 'boss_defeat.dart';
import 'bonus/bonus_session.dart';
import 'cave/cave_session.dart';
import 'components/artifact_component.dart';
import 'components/player_component.dart';
import 'components/boss_component.dart';
import 'components/gate_component.dart';
import 'components/gap_component.dart';
import 'components/enemy_spawner.dart';
import 'components/world_backdrop.dart';
import 'components/world_foreground.dart';
import 'components/tile_platform_component.dart';
import 'game_camera.dart';
import 'game_input.dart';
import 'gate_reveal.dart';
import 'game_spawning.dart';
import 'kaalaman_handler.dart';
import 'level_loader.dart';
import 'run_stats.dart';
import 'stretch_to_fill_viewport.dart';

/// Main Flame game class for ChronoQuest.
/// Manages the game loop, player, enemies, questions, and level state.
///
/// Mixes in ChangeNotifier so HUD/boss-health overlay widgets can react to
/// state changes (lives, score, coins, boss health) via ListenableBuilder —
/// without this, those Flutter overlays are only built once when added and
/// never update again, since Flame doesn't rebuild overlay widgets on its
/// own each frame.
///
class ChronoGame extends FlameGame with HasCollisionDetection, ChangeNotifier {
  /// The game renders into a fixed virtual height that Flame scales to the
  /// real device, rather than drawing in raw device pixels. Without it the
  /// same sprite was ~11% of a desktop window's height and ~22% of a
  /// landscape phone's, which is why the game looked oversized on a phone.
  ///
  /// Uses `StretchToFillViewport` rather than Flame's own
  /// `CameraComponent.withFixedResolution` (which builds a
  /// `FixedResolutionViewport`): that viewport also fixes virtual *width*,
  /// preserving one exact aspect ratio (16:9) uniformly scaled, which
  /// pillarboxes (black bars on the sides) any device whose landscape aspect
  /// is wider than 16:9 — effectively every modern phone. `StretchToFillViewport`
  /// instead keeps virtual height fixed at GameConstants.virtualHeight but
  /// lets virtual *width* track the device's own aspect ratio, so it fills
  /// the real screen edge-to-edge with a uniform (non-distorting) scale on
  /// every device — no black bars, no stretched sprites. `size.y` (what
  /// `groundY` below reads) is unaffected either way — still always exactly
  /// GameConstants.virtualHeight, regardless of device; `size.x` now varies
  /// per device (a wider-than-16:9 phone sees a proportionally wider slice
  /// of world), same as `cameraRightEdgeX` below already expects.
  ChronoGame()
      : super(
          camera: CameraComponent(
            viewport: StretchToFillViewport(
              height: GameConstants.virtualHeight,
            ),
            viewfinder: Viewfinder(),
          ),
        );

  /// Y position of the ground surface — where GroundSection draws the top of
  /// the ground band, flush with the bottom of the viewport.
  ///
  /// `size` here is the camera viewport's virtual size, i.e. the fixed
  /// virtual resolution above, NOT the device canvas (that's `canvasSize`).
  /// So this is a constant 660 on every device, where it used to vary with
  /// the phone's real pixel height.
  double get groundY => size.y - GroundSection.bandHeight;

  /// World x-coordinate of the camera's visible left edge — the player's
  /// worldX offset by the fixed screen position they render at (see
  /// `updateCamera()` in game_camera.dart).
  double get cameraLeftEdgeX {
    // On the gate's trip the camera is not following the player.
    final reveal = gateRevealCameraX;
    if (reveal != null) return reveal;
    final follow = player.worldX - GameConstants.playerX;
    final level = tiledLevel;
    if (level == null || !level.isArena) return follow;
    // A boss arena is one fixed room: the camera follows the player inside it
    // and stops at the walls, and a screen wider than the room centres it.
    final room = level.mapWidth - size.x;
    return room <= 0 ? room / 2 : follow.clamp(0.0, room);
  }

  /// World x-coordinate just past the camera's visible right edge — where
  /// enemies/obstacles/ground should spawn so they enter from off-screen.
  /// One virtual screen-width ahead of the left edge — `size` is the
  /// viewport's virtual size, same as in groundY above.
  double get cameraRightEdgeX => cameraLeftEdgeX + size.x;

  /// Whether [currentLevel] is the last level of [currentEra] — each era has
  /// its own level count (Section 1: 10/5/7/8/8/5), so "the boss level" is
  /// never a fixed number.
  bool get isBossLevel => currentLevel == getEraById(currentEra).levels.length;

  /// The [Level] data for [currentLevel] within [currentEra] — `Level.index`
  /// is 1-based, matching `currentLevel` directly.
  Level get currentLevelData => getEraById(currentEra).levels[currentLevel - 1];

  // Game state
  late PlayerComponent player;
  late GameInput gameInput;

  /// The movement controls to show, set by the screen from the student's
  /// saved choice before the level loads. Changing it later (after a trip to
  /// Settings from the pause menu) goes through `gameInput.setScheme`.
  ControlScheme controlScheme = ControlScheme.joystick;

  /// The pre-Phase-4 runtime spawners, created only on levels with no
  /// authored `.tmx` (see game_spawning.dart).
  ///
  /// Nullable rather than `late` on purpose: `setupSpawning()` became async
  /// in Phase 4 (it reads the level file from the asset bundle), so there is
  /// now a window where `update()` runs before setup has finished. With
  /// `late` that window threw a LateInitializationError on the first frame;
  /// null simply means "not spawning yet", which `updateSpawning` checks.
  EnemySpawner? spawner;
  GroundSpawner? groundSpawner;

  // Maintained by GroundSection's onMount/onRemove (see gap_component.dart)
  // so PlayerComponent can check ground collision without scanning/filtering
  // game.children every frame — that scan runs 60x/sec across every enemy,
  // coin, and wall on screen too, which adds up.
  final List<GroundSection> groundSections = [];

  // Maintained by TilePlatformComponent's onMount/onRemove, mirrors
  // groundSections above — lets PlayerComponent check elevated-platform
  // landings without scanning game.children every frame.
  final List<TilePlatformComponent> platforms = [];

  /// The authored Tiled level this attempt is playing, or null when the
  /// level has no `.tmx` yet and fell back to the procedural spawner
  /// (GAMEPLAY-V2.md Section 11, Phase 4).
  ///
  /// Doubles as the "is this level authored" flag: `updateSpawning` skips
  /// the runtime spawners when it is set, and `checkLevelEnd` uses the
  /// authored `exit` position instead of `Level.lengthUnits`. One field
  /// rather than a separate bool, so the two can't disagree.
  LoadedLevel? tiledLevel;

  String currentEra = 'spanish';
  int currentLevel = 1;

  /// The shared hearts pool (GAMEPLAY-V2.md section 8) — seeded from the
  /// persistent `HeartsState` count by `GameScreen` at construction, and
  /// spent by every damage event in this level. Not a level-local counter:
  /// [onHeartLost] pushes each loss straight back to the persisted pool, so
  /// running out mid-level really does lock out the next attempt too.
  int hearts = GameConstants.maxHearts;

  /// Fired once per heart lost, so the caller (GameScreen) can persist the
  /// new count to the same `HeartsState` pool shown on the menu screens.
  Function()? onHeartLost;

  /// Fired once per heart given back (a heart pickup, the halfway flag), so the
  /// caller can put it in the same persisted pool.
  Function()? onHeartGained;

  /// What happened in this try, for the rules and badges that look back over it.
  final RunStats stats = RunStats();

  /// The golden artifact's portal and bonus round (bonus_handler.dart).
  final BonusSession bonus = BonusSession();

  /// The level's underground cave: whether it is done, whether the student is down
  /// there, and the pipe that leads to it (cave_handler.dart).
  final CaveSession cave = CaveSession();

  /// Called for every coin picked up, so the wallet gets it at once and quitting or
  /// closing the game cannot lose it.
  void Function()? onCoinCollected;

  /// Attack charges (GAMEPLAY-V2.md Section 4) — a level-local resource,
  /// same shape as [hearts]: every level starts fresh at
  /// `CombatConstants.kaalamanStart`, not carried over or persisted. This
  /// is a different layer from the persistent, Hive-backed `HeartsState`
  /// pool `hud_overlay.dart` references — there is no persistent Kaalaman
  /// pool. Real rewards (correct artifact answers) are Phase 3; until then
  /// this is only spent by attacking and granted by the debug key (see
  /// kaalaman_handler.dart).
  int kaalaman = CombatConstants.kaalamanStart;

  /// Answer-point progress shown in the HUD pill: how many gates and
  /// artifacts this level has, and how many the student has cleared. Totals
  /// are set when the level is built (authored count for Tiled levels, the
  /// fixed `CombatConstants` counts for procedural ones) and stay 0 on boss
  /// levels, which have neither.
  int artifactsTotal = 0;
  int artifactsClaimed = 0;

  /// Distinct artifacts the student has answered at all, right or wrong.
  ///
  /// This, not [artifactsClaimed], is what the end gate requires. Demanding
  /// *correct* answers would drive every student to 100% and leave the
  /// teacher dashboard measuring nothing — no error rates, no weak topics,
  /// no learning gain. A wrong answer still shows the explanation, still
  /// counts here, and still reaches the dashboard as the wrong answer it was.
  int artifactsAnswered = 0;

  /// Whether the end gate's requirement is met.
  bool get canPassEndGate => artifactsAnswered >= artifactsTotal;

  /// How many artifacts the student still has to reach.
  int get artifactsRemaining =>
      (artifactsTotal - artifactsAnswered).clamp(0, artifactsTotal);

  /// The camera trip to the gate that plays when the last artifact is answered
  /// (gate_reveal.dart). Null the rest of the time. While it is set the world
  /// does not update, and [gateRevealCameraX] is where the camera looks from.
  GateReveal? gateReveal;
  double? gateRevealCameraX;

  /// The last hit on a boss: while it plays (about eight seconds) the world stands still and it
  /// owns the camera and draws the cracks, the explosion, the coins and the medal. Null the rest
  /// of the time.
  BossDefeatSequence? bossDefeat;
  Component? _bossDefeatLayer;
  BossComponent? _defeatedBoss;

  /// How far the picture is shaken, in world units; zero except while the gate
  /// is opening (gate_reveal.dart).
  final Vector2 cameraShake = Vector2.zero();

  /// True while the "you still have artifacts to find" notice is on screen.
  bool gateLockedNoticeShowing = false;
  DateTime? _gateNoticeUntil;

  /// Shows the locked-gate notice, if one isn't already up.
  ///
  /// Called from the player's update loop, so it fires on every frame the
  /// student pushes against the gate — the flag and the wall-clock cooldown
  /// are what keep that from restarting the notice continuously.
  void showGateLockedNotice() {
    final until = _gateNoticeUntil;
    if (gateLockedNoticeShowing) return;
    if (until != null && DateTime.now().isBefore(until)) return;

    gateLockedNoticeShowing = true;
    _gateNoticeUntil = DateTime.now().add(const Duration(seconds: 4));
    if (isMounted) {
      overlays.add('GateLockedOverlay');
      notifyListeners();
    }
  }

  void dismissGateLockedNotice() {
    if (!gateLockedNoticeShowing) return;
    gateLockedNoticeShowing = false;
    if (isMounted) {
      overlays.remove('GateLockedOverlay');
      notifyListeners();
    }
  }

  /// Seconds accumulated toward the next regenerated charge; see
  /// `updateKaalamanRegen` in kaalaman_handler.dart.
  double kaalamanRegenTimer = 0;

  int score = 0;
  int playerCoins = 0;
  bool questionShowing = false;
  bool bossPhase = false;
  bool shieldActive = false;

  /// Switches the Shield on (one charge from the wallet copy): the next hit, from an enemy, a
  /// minion or a boss attack, or the next wrong answer, is turned away. Does nothing without a
  /// charge or when it is already on. Returns whether it switched on.
  bool activateShield() {
    if (playerPowerUps.shield <= 0 || shieldActive) return false;
    shieldActive = true;
    playerPowerUps.shield--;
    onPowerUpUsed?.call('shield');
    stats.powerUpsUsed++;
    audioService.playPowerup();
    notifyState();
    return true;
  }
  Question? currentQuestion;
  BossComponent? boss;

  /// Which answer point opened the question currently on screen, if any.
  /// Exactly one is non-null while an artifact or gate question is up; both
  /// are null for boss questions, which take `quiz_handler.dart`'s path.
  ArtifactComponent? activeArtifact;

  /// This attempt's question supply (GAMEPLAY-V2.md Section 14, Phase 3).
  /// Per-attempt, not static: two levels played in one session must not
  /// share a served-set. Built in [setupSpawning].
  QuestionPool? questionPool;

  /// Serves one question for an artifact or gate, avoiding [exclude] so a
  /// retry is guaranteed to differ. Null only when the level has no
  /// authored content at all.
  Question? drawQuestion({Question? exclude}) =>
      questionPool?.draw(exclude: exclude);
  List<QuestionSnapshot> answers = [];

  // Powerups
  /// This level's own copy of the student's power-ups, for the question card to show. It is
  /// not the wallet: every use is reported through [onPowerUpUsed], and the screen takes it
  /// out of the wallet and saves it at once.
  PowerUps playerPowerUps = PowerUps();

  /// Called when a power-up is used, with its kind's name ('fiftyFifty', 'shield' or
  /// 'timeFreeze', the names of `PowerUpKind`).
  void Function(String kind)? onPowerUpUsed;

  /// Called when a power-up is picked up in the level (one a minion of the boss's wave dropped),
  /// with its kind's name. The screen puts it in the wallet and saves it at once, like a bought one.
  void Function(String kind)? onPowerUpGained;

  /// One more power-up of [kind] ('fiftyFifty', 'shield' or 'timeFreeze'): for this level's own
  /// copy (the question card shows it) and, through [onPowerUpGained], for the wallet.
  void gainPowerUp(String kind) {
    switch (kind) {
      case 'fiftyFifty':
        playerPowerUps.fiftyFifty++;
      case 'shield':
        playerPowerUps.shield++;
      case 'timeFreeze':
        playerPowerUps.timeFreeze++;
      default:
        return;
    }
    onPowerUpGained?.call(kind);
    notifyListeners();
  }

  // Services
  final AudioService audioService = AudioService();
  final ApiService apiService = ApiService();

  // Callbacks for navigation
  Function(int score, int correct, int total, List<QuestionSnapshot> answers)?
      onLevelComplete;
  Function()? onLevelFailed;

  /// Called once the server has the result, so the student's score (which the
  /// server adds to) can be fetched again. Not called if the post failed.
  Function()? onResultSubmitted;

  // Elapsed time tracking
  final Stopwatch _stopwatch = Stopwatch();

  // Time tracking for animation
  double _gameTime = 0;
  @override
  double currentTime() => _gameTime;

  // Character selection
  String selectedCharacterId = 'boy';

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    // IMPORTANT: Flame's Images cache defaults to looking under
    // 'assets/images/'. Our pubspec.yaml declares images directly under
    // 'assets/characters/', 'assets/bosses/', 'assets/enemies/', etc.
    // Without this line, every game.loadSprite(...) call in the whole
    // game (player, enemies, boss) throws a "file not found" exception,
    // which is why nothing was rendering.
    images.prefix = 'assets/';

    // Camera: the player's worldX is drawn at a fixed screen offset
    // (GameConstants.playerX) rather than the player moving on screen —
    // see updateCamera() in game_camera.dart, called from update() below.
    camera.viewfinder.anchor = Anchor.topLeft;

    // Real parallax background using the actual era artwork. Its own
    // update() derives layer offsets from the camera's movement — see
    // WorldBackdrop.
    //
    // Mounted as the camera's backdrop rather than a direct child of the
    // game: the backdrop renders inside the viewport, so it is scaled to the
    // virtual resolution along with the world, and it stays put as the
    // camera moves — which is what a parallax layer wants. A direct child
    // would be drawn in raw canvas pixels and no longer line up.
    installBackdrop();

    // Player — lives in world space so the camera transform applies to it.
    player = PlayerComponent(characterId: selectedCharacterId);
    world.add(player);

    // On-screen joystick + jump/attack buttons (game_input.dart) — added to
    // the viewport, so they read player input regardless of where the
    // camera is looking.
    gameInput = GameInput(game: this, scheme: controlScheme);
    gameInput.setup();

    // Level content (game_spawning.dart): an authored Tiled map when one
    // exists, else the procedural spawner. After `player` exists — the
    // Tiled path repositions the player onto the map's `spawn` object, and
    // EnemySpawner seeds its distance tracking from the player's worldX.
    // Awaited so no frame can run against a half-built level.
    await buildLevelContent();

    // Start timer
    _stopwatch.start();

    // Get the sound effects ready, then play the BGM. Not awaited: audio must
    // never hold up the level.
    unawaited(audioService.preloadSfx());
    startMusic();
  }

  // The three steps of onLoad that the bonus round (bonus/bonus_game.dart)
  // replaces with its own. For a level they are exactly what onLoad did before.

  /// The level's content: an authored map or the procedural spawner.
  @protected
  Future<void> buildLevelContent() => setupSpawning();

  /// What is drawn behind and in front of the world: the era's backdrop, and the
  /// leaves, grass, mist and darker corners that pass in front of the player (in
  /// the viewport, drawn over the world, under the on-screen controls).
  @protected
  void installBackdrop() {
    camera.backdrop = WorldBackdrop();
    camera.viewport.add(WorldForeground());
  }

  /// Set when the screen that shows this game is being left. Music asked for after that (a
  /// level that finished loading late, the era's track after a bonus round) is not started, or
  /// it would play on over the menus.
  bool leftScreen = false;

  /// The music: a boss level has its own, not the era's.
  @protected
  void startMusic() {
    if (leftScreen) return;
    if (isBossLevel) {
      audioService.playBossBgm();
    } else {
      audioService.playBgm(currentEra);
    }
  }

  /// Longest stretch of game time one frame may advance. A stall longer than
  /// this (playtest: dropping off the internet) is treated as this long,
  /// so the game pauses for the stall instead of jumping forward through it.
  static const double maxFrameDt = 0.1;

  /// Longest single simulation step. A late frame is split into steps no
  /// longer than this rather than run as one big step.
  ///
  /// Playtest bug: the game took each frame's full elapsed time as one step,
  /// and ground contact is only checked once per step. After a stall the
  /// player moved hundreds of units in one go, past solid ground and into a
  /// gap, and a long fall step could also skip past the 20-unit landing band
  /// (game_collision.dart) and drop through the floor. At 1/60 s the fastest
  /// fall moves about 11 units per step.
  static const double maxStepDt = 1 / 60;

  @override
  void updateTree(double dt) {
    // The boss has fallen: the world stands still (a zero-length step still mounts new
    // components), only the defeat moves.
    final defeat = bossDefeat;
    if (defeat != null) {
      super.updateTree(0);
      defeat.step(dt > maxFrameDt ? maxFrameDt : dt, reducedMotion: PlatformDispatcher.instance.accessibilityFeatures.disableAnimations);
      updateCamera();
      if (defeat.drawsHero) player.hiddenForVictory = true;
      if (defeat.done) _finishBossDefeat();
      return;
    }
    // The camera trip to the gate: the world stands still, only the trip moves.
    final reveal = gateReveal;
    if (reveal != null) {
      reveal.step(dt > maxFrameDt ? maxFrameDt : dt);
      return;
    }
    // Always at least one call, even for a zero-length frame: Flame also
    // mounts newly added components inside updateTree.
    var remaining = dt > maxFrameDt ? maxFrameDt : dt;
    do {
      final step = remaining > maxStepDt ? maxStepDt : remaining;
      super.updateTree(step);
      remaining -= step;
    } while (remaining > 1e-6);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _gameTime += dt;
    _tryShowTip();
    // The student moved the joystick: the "move" tip was waiting for that.
    if (activeTip?.control == TourControl.move && gameInput.horizontal.abs() > 0.3) {
      closeTourTip();
    }
    // The question is over: its tips are no use any more.
    if (!questionShowing &&
        (_pendingTips.any(_isQuestionTip) ||
            (activeTip != null && _isQuestionTip(activeTip!)))) {
      _dropQuestionTips();
    }

    // Set after super.update(dt) so it reflects this frame's player
    // movement, not last frame's (avoids a one-frame lag).
    updateCamera();

    // Nothing spawns or counts while the camera is on the gate.
    if (gateReveal != null) return;

    // A boss arena starts the fight as soon as the level is up: the boss is
    // already in the room.
    if (!bossPhase && !levelEnded && (tiledLevel?.isArena ?? false)) {
      startBossFight();
    }

    if (!questionShowing && !bossPhase) {
      updateKaalamanRegen(dt);
      updateSpawning(dt);
      checkLevelEnd();
      checkGateEntered();
    } else if (!questionShowing) {
      // In the boss fight a student at 0 still earns a charge back slowly.
      updateKaalamanRegen(dt);
    }
  }

  // ─── GAME EVENTS ──────────────────────────────────────────────────────────

  void onPlayerJump() {
    if (bossDefeat != null) return _skipBossDefeat();
    if (gateReveal != null) return gateReveal!.skip();
    if (!questionShowing) {
      player.jump();
      _tipActionDone(TourControl.jump);
    }
  }

  void onPlayerAttack() {
    if (bossDefeat != null) return _skipBossDefeat();
    if (gateReveal != null) return gateReveal!.skip();
    if (!questionShowing) {
      player.attack();
      _tipActionDone(TourControl.attack);
    }
  }

  /// Spends one heart from the shared pool and plays the hurt reaction.
  /// Returns true when that was the last heart and the level has been
  /// failed.
  bool loseLife() {
    if (practice) {
      // The practice room: the hit is shown, but no heart is spent and the level goes on.
      player.triggerHurt();
      return false;
    }
    hearts--;
    player.triggerHurt();
    onHeartLost?.call();
    notifyListeners(); // hearts changed
    if (hearts > 0) return false;
    showLevelFailed();
    return true;
  }

  /// Gives one heart back, up to the five. False, with nothing changed, when the
  /// hearts are already full.
  bool gainHeart() {
    if (hearts >= GameConstants.maxHearts) return false;
    hearts++;
    onHeartGained?.call();
    notifyListeners(); // hearts changed
    return true;
  }

  /// The student has passed the halfway flag: one heart back, once per try, and a
  /// fall no longer puts them back before it.
  void reachFlag(double flagX) {
    if (stats.flagReached) return;
    stats.flagReached = true;
    stats.checkpointX = flagX;
    gainHeart();
    audioService.playFlag();
  }

  /// Lets [QuizHandler] (quiz_handler.dart) notify overlay listeners, since
  /// [notifyListeners] is protected and can't be called from an extension.
  void notifyState() => notifyListeners();

  /// How far the player still has to walk to the end gate, in world units, once
  /// every artifact is answered and the gate is the only thing between them
  /// and the exit. Null before then, when there is no gate to head for, or once
  /// it has opened. Zero when standing at it.
  ///
  /// Measured from the player's right edge to where they are held in front of
  /// the gate (`CombatConstants.gateStandoff` short of it), so it reads 0 at
  /// the spot they actually stop.
  double? gateDistanceUnits() {
    if (artifactsTotal == 0 || !canPassEndGate) return null;
    for (final gate in world.children.whereType<GateComponent>()) {
      if (!gate.isLevelExit || gate.entered) continue;
      final playerRight = player.position.x + player.size.x;
      // A shut gate holds the student a little short of it; an open one is
      // walked into, so it counts to where the level ends (the doorway's near edge).
      final target = gate.opened
          ? gate.enterX + player.size.x / 2
          : gate.position.x - CombatConstants.gateStandoff;
      final left = target - playerRight;
      return left < 0 ? 0 : left;
    }
    return null;
  }

  void playerFellInGap() {
    stats.falls++;
    audioService.playSplash();
    if (!loseLife()) player.respawn();
  }

  /// Player failed to jump over a wall obstacle in time. Same damage as
  /// falling in a gap, but no respawn — the player didn't fall anywhere,
  /// they just took a hit, and the wall keeps scrolling past.
  void playerHitObstacle() => loseLife();

  void collectCoin({bool onHighPlatform = false}) {
    if (onHighPlatform) stats.highCoinsTaken++;
    playerCoins++;
    score += 5;
    audioService.playCoin();
    onCoinCollected?.call();
    notifyListeners(); // coins/score changed
  }

  // ─── LEVEL STATE ──────────────────────────────────────────────────────────

  /// Where this level finishes, in world x.
  ///
  /// An authored level ends at its Tiled `exit` object — the spot a person
  /// chose (GAMEPLAY-V2.md Section 11). A level without a `.tmx` yet falls
  /// back to `Level.lengthUnits`, the Phase 2 interim rule, which is a
  /// global default rather than anything authored.
  double get levelEndX => tiledLevel?.exitX ?? currentLevelData.lengthUnits;

  /// A level ends on reaching [levelEndX], not "all enemies dead" — enemies
  /// no longer gate progress (GAMEPLAY-V2.md Section 14, Phase 2: contact
  /// damage + Kaalaman replace the quiz-on-contact loop, so a level must be
  /// finishable without killing a single enemy).
  void checkLevelEnd() {
    if (player.worldX >= levelEndX) {
      if (isBossLevel && !bossPhase) {
        startBossFight();
      } else if (!isBossLevel) {
        levelComplete();
      }
    }
  }

  /// A boss's last hit: starts the defeat (cracks, explosion, coins, medal). False when the
  /// phone is set to remove animations: the boss then lies defeated for a second, as it used to,
  /// and the level ends.
  bool beginBossDefeat(BossComponent boss) {
    if (bossDefeat != null) return true;
    if (PlatformDispatcher.instance.accessibilityFeatures.disableAnimations) return false;
    final art = artSizeOf(boss.defeatedSprite);
    final stage = BossDefeatStage(
      viewSize: size.clone(),
      normalTopLeft: Vector2(cameraLeftEdgeX, 0),
      bossFoot: Vector2(boss.position.x + boss.size.x / 2, boss.position.y + boss.size.y),
      heroFoot: Vector2(player.position.x + player.size.x / 2, player.position.y + player.size.y),
      bossArtSize: art,
      bossFlipped: boss.facesRight,
      bossSprite: boss.defeatedSprite,
      heroWinSprite: null,
      groundY: groundY,
      medalColor: eraCardColor(currentEra),
      bossName: bossDisplayName(getEraById(boss.eraId).bossName),
      pieces: <DefeatPiece>[],
    );
    final sequence = BossDefeatSequence(
      stage: stage,
      sounds: BossDefeatSounds(
        rumble: audioService.playBossRumble,
        crack: () {},
        boom: audioService.playBossBoom,
        clatter: audioService.playBossClatter,
        coin: audioService.playCoin,
        medal: audioService.playBossMedal,
        win: audioService.playBossWin,
      ),
    )..story = BossDefeatTimes.hit;
    _stopwatch.stop(); // the fall is not part of the time the student took
    bossDefeat = sequence;
    _defeatedBoss = boss;
    boss.hideArt = true;
    final layer = _BossDefeatLayer(sequence);
    _bossDefeatLayer = layer;
    camera.viewport.add(layer);
    sequence.step(0); // the last hit lands at once
    updateCamera();
    unawaited(_loadDefeatArt(stage));
    return true;
  }

  /// Cuts the boss picture into squares and loads the hero's cheering picture, a moment after the
  /// defeat starts (the squares are only needed at the explosion).
  Future<void> _loadDefeatArt(BossDefeatStage stage) async {
    try {
      final pieces = await sampleDefeatPieces(stage.bossSprite, stage.bossArtSize);
      stage.pieces.addAll(pieces);
    } catch (_) {}
    try {
      stage.heroWinSprite = await loadSprite('characters/${player.characterId}_win.png');
    } catch (_) {}
  }

  void _skipBossDefeat() {
    final d = bossDefeat;
    if (d == null || !d.canSkip) return;
    d.skip();
  }

  void _finishBossDefeat() {
    final boss = _defeatedBoss;
    _bossDefeatLayer?.removeFromParent();
    _bossDefeatLayer = null;
    bossDefeat = null;
    _defeatedBoss = null;
    camera.viewfinder.zoom = 1;
    player.hiddenForVictory = false;
    updateCamera();
    boss?.finishDefeat();
  }

  // ─── IN-LEVEL TIPS ────────────────────────────────────────────────────────
  // A tip is asked for while the level plays, and shown once what it points at is
  // there and on screen. A tip about a thing in the level pauses the game until
  // "Got it"; a tip about a control (jump, attack) leaves the game running and closes
  // when the student really uses it. Each shows once per phone (saved).
  final List<TourTip> _pendingTips = [];
  final Set<String> _tipsAsked = {};
  final Set<String> _followSeen = {};
  // Game time after which a queued tip may show: lets new components finish loading,
  // and gives a breath after the last tip.
  double _tipReadyAt = 0;

  /// The tip on screen now, or null.
  TourTip? activeTip;

  /// Where the thing it points at is on the overlay (the same pixels as the canvas).
  Rect? activeTipRect;

  /// Asks for a tip once: skipped if the phone already showed it or it is queued.
  void requestTip(
    String id,
    String title,
    String body, {
    String? hint,
    TourControl control = TourControl.none,
    PositionComponent? Function()? follow,
    Key? hudKey,
  }) {
    if (_tipsAsked.contains(id) || StorageService.hasSeenTip(id)) return;
    _tipsAsked.add(id);
    if (_pendingTips.isEmpty && activeTip == null) _tipReadyAt = _gameTime + 0.5;
    _pendingTips.add(TourTip(
      id: id,
      title: title,
      body: body,
      hint: hint,
      control: control,
      follow: follow,
      hudKey: hudKey,
    ));
  }

  /// Question tips (ids start with "q_") belong to the question card; every other tip to the level.
  static bool _isQuestionTip(TourTip tip) => tip.id.startsWith('q_');

  /// True while a tip the game itself paused is on screen (so closing it resumes the game;
  /// a tip over a question card finds the game already paused and leaves it so).
  bool _pausedByTip = false;

  // Game time before which a HUD widget is not looked for again; and how many more times the
  // question card's clock may look for a card tip (a part of the card that never shows up, such
  // as the power-ups after an answer, must not be searched for all through the question).
  double _hudProbeAt = 0;
  int _pollBudget = 0;

  void _tryShowTip() {
    if (activeTip != null || _pendingTips.isEmpty) return;
    // A question pauses the game, so no game time passes while its card is open.
    if (!questionShowing && _gameTime < _tipReadyAt) return;
    for (final tip in List.of(_pendingTips)) {
      // On a question card only its own tips; in the level only the level's.
      if (_isQuestionTip(tip) != questionShowing) continue;
      Rect? rect;
      if (tip.control != TourControl.none) {
        rect = _controlRect(tip.control);
        if (rect == null) continue;
      } else if (tip.hudKey != null) {
        // Looking for a widget walks the screen's widget tree: not every frame.
        if (!questionShowing && _gameTime < _hudProbeAt) continue;
        rect = _hudRect(tip.hudKey!);
        if (rect == null) {
          _hudProbeAt = _gameTime + 0.3;
          continue; // not on screen yet
        }
      } else if (tip.follow != null) {
        final thing = tip.follow!();
        if (thing == null) continue; // not there yet
        if (!thing.isMounted) {
          // It came and went (a hopper killed before it was seen): no tip for it.
          if (_followSeen.contains(tip.id)) _pendingTips.remove(tip);
          continue;
        }
        _followSeen.add(tip.id);
        rect = _worldRect(thing);
        if (!Rect.fromLTWH(0, 0, canvasSize.x, canvasSize.y).contains(rect.center)) {
          continue; // wait until it is on screen
        }
      }
      _pendingTips.remove(tip);
      activeTip = tip;
      activeTipRect = rect;
      if (!tip.waitsForAction && !paused) {
        pauseEngine();
        _pausedByTip = true;
      }
      overlays.add('TourTip');
      return;
    }
  }

  /// A widget on the HUD or the question card, as a rectangle on the overlay. Null when it
  /// is not on screen (yet).
  Rect? _hudRect(Key key) {
    final root = WidgetsBinding.instance.rootElement;
    final here = buildContext?.findRenderObject();
    if (root == null || here is! RenderBox || !here.attached) return null;
    final box = findRenderBoxByKey(root, key);
    if (box == null) return null;
    // Both corners, so a card that is scaled down to fit (FittedBox) is measured as drawn.
    final a = here.globalToLocal(box.localToGlobal(Offset.zero));
    final b = here.globalToLocal(box.localToGlobal(box.size.bottomRight(Offset.zero)));
    return Rect.fromPoints(a, b);
  }

  /// A thing in the level, as a rectangle on the screen.
  Rect _worldRect(PositionComponent c) {
    final a = camera.localToGlobal(c.positionOfAnchor(Anchor.topLeft));
    final b = camera.localToGlobal(c.positionOfAnchor(Anchor.bottomRight));
    return Rect.fromPoints(Offset(a.x, a.y), Offset(b.x, b.y));
  }

  /// The joystick, the jump button or the attack button, as a rectangle on the screen.
  Rect? _controlRect(TourControl control) {
    final PositionComponent? piece = switch (control) {
      TourControl.move =>
        gameInput.scheme == ControlScheme.joystick ? gameInput.joystick : null,
      TourControl.jump => gameInput.jumpButton,
      TourControl.attack => gameInput.attackButton,
      TourControl.none => null,
    };
    if (piece == null) return null;
    final a = camera.viewport.localToGlobal(piece.positionOfAnchor(Anchor.topLeft));
    final b = camera.viewport.localToGlobal(piece.positionOfAnchor(Anchor.bottomRight));
    return Rect.fromPoints(Offset(a.x, a.y), Offset(b.x, b.y));
  }

  /// "Got it" (or Skip, or doing what the tip asked): saves the tip as seen, hides it,
  /// and lets the level run again if it had paused it.
  void closeTourTip() {
    final tip = activeTip;
    if (tip == null) return;
    StorageService.markTipSeen(tip.id).ignore();
    activeTip = null;
    activeTipRect = null;
    overlays.remove('TourTip');
    if (_pausedByTip) {
      _pausedByTip = false;
      resumeEngine();
    }
    _tipReadyAt = _gameTime + 0.8;
    // On a question card no game time passes: its next tip comes after a short breath.
    if (questionShowing) {
      _tipBreathUntil = DateTime.now().add(const Duration(milliseconds: 500));
      _pollBudget = 20; // a tip was just read: the next one gets its own two seconds
    }
  }

  // Real time before which the question card shows no tip (it slides in; or a tip was just closed).
  DateTime _tipBreathUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Called by the question card's own clock: the game is paused behind the card, so update()
  /// does not run, and the card's parts need a few tries to be on screen.
  void pollTips() {
    if (!questionShowing || activeTip != null || _pollBudget <= 0) return;
    if (DateTime.now().isBefore(_tipBreathUntil)) return;
    if (_pendingTips.any(_isQuestionTip)) {
      _pollBudget--; // about two seconds of looking (the clock calls this ten times a second)
      _tryShowTip();
    }
  }

  /// A question just opened (the game is paused behind its card): asks for the card's tips.
  /// Its parts slide in, so look for them a few times.
  void requestQuestionTips() {
    requestTip(
      'q_answers',
      T('Piliin ang sagot'),
      T('Pindutin ang tamang sagot. Ang maling sagot ay may paliwanag para matuto ka.'),
      hudKey: TourKeys.qAnswers,
    );
    requestTip(
      'q_timer',
      T('Ang oras'),
      T('May limitadong oras ang bawat tanong. Humihinto ang oras habang binabasa mo ang mga tip.'),
      hudKey: TourKeys.qTimer,
    );
    requestTip(
      'q_powerups',
      T('Mga power-up'),
      T('Pindutin ang isa para gamitin. Ang 50/50 ay nagtatanggal ng dalawang maling sagot, at pinahihinto ng Time Freeze ang oras.'),
      hudKey: TourKeys.qPowerups,
    );
    // The card slides in first; the card's clock then calls pollTips() until a tip shows.
    _tipBreathUntil = DateTime.now().add(const Duration(milliseconds: 600));
    _pollBudget = 20;
  }

  /// The question is over: its tips are no use any more. A tip not shown yet may come back with
  /// the next question.
  void _dropQuestionTips() {
    final stale = _pendingTips.where(_isQuestionTip).toList();
    for (final tip in stale) {
      _pendingTips.remove(tip);
      _tipsAsked.remove(tip.id);
    }
    if (activeTip != null && _isQuestionTip(activeTip!)) closeTourTip();
  }

  /// The student used a control: closes the tip that was waiting for it.
  void _tipActionDone(TourControl control) {
    if (activeTip?.control == control) closeTourTip();
  }

  void startBossFight() {
    bossPhase = true;
    requestTip(
      'boss_rune',
      T('Lapitan ang rune'),
      T('Lapitan ang rune para sumagot. Lalabas ang tanong habang may paparating na atake.'),
      follow: () => boss?.rune,
    );
    final level = tiledLevel;
    if (level != null &&
        level.isArena &&
        kaalaman < CombatConstants.bossStartCharges) {
      kaalaman = CombatConstants.bossStartCharges;
    }
    boss = BossComponent(
      eraId: currentEra,
      arena: level != null && level.isArena ? level : null,
    );
    world.add(boss!);
    overlays.add('BossHealthOverlay');
  }

  /// Set once a level has completed or failed, so it can only end once.
  /// Completion can be reached two ways (the end gate, and the exit marker's
  /// distance check) and a hit can land during the crumble effect; without
  /// this a student could complete a level twice or fail one they had won.
  bool levelEnded = false;

  /// The practice room: hearts are never lost, and nothing is sent to the server or
  /// saved as progress. Set by the practice route before the level starts.
  bool practice = false;

  /// The tour tips of a first level (the practice room, or level 1 of the first era): the
  /// controls first (the student does each one), then each part of the HUD. Each shows once
  /// per phone, so whichever of the two the student plays first gets them.
  void requestLevelTips() {
    if (controlScheme == ControlScheme.joystick) {
      requestTip(
        'hud_move',
        T('Gumalaw'),
        T('Hilahin ang joystick para maglakad.'),
        hint: T('Subukan mo na!'),
        control: TourControl.move,
      );
    }
    requestTip(
      'hud_jump',
      T('Tumalon'),
      T('Pindutin ang tumalon na button para lumundag sa butas.'),
      hint: T('Subukan mo na!'),
      control: TourControl.jump,
    );
    requestTip(
      'hud_attack',
      T('Pag-atake'),
      T('Pindutin ang atake na button para tamaan ang kaaway.'),
      hint: T('Subukan mo na!'),
      control: TourControl.attack,
    );
    requestTip(
      'hud_hearts',
      T('Ang buhay mo'),
      T('Ito ang buhay mo. Nawawalan ka ng isa kapag natamaan ka. Kapag naubos, tapos ang level.'),
      hudKey: TourKeys.hearts,
    );
    requestTip(
      'hud_kaalaman',
      T('Ang Kaalaman mo'),
      T('Ginagamit ito sa pag-atake. Ang tamang sagot sa artifact ay nagbibigay ng dagdag.'),
      hudKey: TourKeys.kaalaman,
    );
    requestTip(
      'hud_artifacts',
      T('Mga artifact'),
      T('Hanapin ang mga artifact at sagutin ang tanong. Kapag nasagot lahat, bubukas ang pinto.'),
      hudKey: TourKeys.artifacts,
    );
    requestTip(
      'hud_stats',
      T('Puntos at barya'),
      T('Ang bituin ay puntos mo, at ang barya ay pambili sa tindahan.'),
      hudKey: TourKeys.stats,
    );
    requestTip(
      'hud_pause',
      T('I-pause'),
      T('Dito mag-pause, mag-retry, o umalis sa level.'),
      hudKey: TourKeys.pause,
    );
  }

  void levelComplete() {
    if (levelEnded) return;
    levelEnded = true;
    _stopwatch.stop();
    pauseEngine();
    audioService.playLevelComplete();

    // Scored per distinct question, taking the best attempt — not per
    // recorded attempt.
    //
    // Phase 3 lets a wrong answer be retried (GAMEPLAY-V2.md Section 6:
    // "There is no dead end"), and every attempt is still logged to
    // `answers` because Section 12 requires the payload to carry them all.
    // Counting raw attempts would mean a student who got every question
    // right on the second try scored 50% and one star, which inverts the
    // teaching goal: the explanation panel exists to be learned from, so
    // learning from it must not be punished. Retrying still costs real
    // things — time, charges, and an artifact's reward drops from 2 to 1.
    //
    // `answers` itself is untouched, so `_submitResult` posts exactly the
    // same array shape it always did.
    final bestByQuestion = <String, bool>{};
    for (final a in answers) {
      bestByQuestion[a.questionId] =
          (bestByQuestion[a.questionId] ?? false) || a.isCorrect;
    }
    var correct = bestByQuestion.values.where((ok) => ok).length;
    var total = bestByQuestion.length;

    // A level with artifacts is scored per artifact: the student answered ten,
    // so the screen says "x/10", whatever the number of distinct questions.
    // Counting distinct questions gave "5/5" on a level of ten artifacts,
    // because the question bank holds only five per level and the pool serves
    // them twice (playtest, 2026-10-06). Claimed means answered correctly at
    // some attempt, so the best-attempt rule above still holds.
    if (artifactsTotal > 0) {
      total = artifactsTotal;
      correct = artifactsClaimed.clamp(0, artifactsTotal);
    }
    final percentage = total > 0 ? (correct / total * 100).round() : 0;

    // Check perfect level bonus
    if (correct == total && total > 0) {
      score += 50;
    }

    // Submit result (never in the practice room)
    if (!practice) _submitResult(percentage);

    // Notify game screen
    onLevelComplete?.call(score, correct, total, answers);
  }

  void showLevelFailed() {
    if (levelEnded) return;
    levelEnded = true;
    _stopwatch.stop();
    pauseEngine();
    audioService.playLevelFailed();
    onLevelFailed?.call();
  }

  Future<void> _submitResult(int percentage) async {
    try {
      await apiService.submitResult(QuizResult(
        era: currentEra,
        level: currentLevel,
        type: isBossLevel ? 'post_test' : 'pre_test',
        correctAnswersCount: answers.where((a) => a.isCorrect).length,
        totalQuestions: answers.length,
        percentage: percentage,
        timeTakenTotal: _stopwatch.elapsed.inSeconds,
        questionSnapshots: answers,
      ));
      onResultSubmitted?.call();
    } catch (_) {
      // Silently fail — result can be retransmitted later
    }
  }
}

/// Draws the boss defeat over the world, in the units of the virtual screen.
class _BossDefeatLayer extends Component {
  final BossDefeatSequence sequence;
  _BossDefeatLayer(this.sequence);

  @override
  void render(Canvas canvas) => sequence.render(canvas);
}

/// The name of a boss on the banner.
String bossDisplayName(String bossId) {
  switch (bossId) {
    case 'bakunawa':
      return 'Bakunawa';
    case 'corruption_boss':
      return 'Corruption Boss';
    case 'governor':
      return 'Governor';
    case 'general':
      return 'General';
    case 'commander':
      return 'Commander';
    default:
      return bossId.isEmpty ? 'Boss' : bossId[0].toUpperCase() + bossId.substring(1);
  }
}
