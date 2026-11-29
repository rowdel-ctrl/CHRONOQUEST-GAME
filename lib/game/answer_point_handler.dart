import 'package:flame/components.dart' show Vector2;
import '../core/combat_constants.dart';
import '../models/codex_entry.dart';
import '../models/question.dart';
import '../models/quiz_result.dart';
import '../services/storage_service.dart';
import 'bonus_handler.dart';
import 'chrono_game.dart';
import 'components/artifact_component.dart';
import 'components/gate_component.dart';
import 'components/praise_component.dart';
import 'gate_reveal.dart';
import 'kaalaman_handler.dart';

/// The question flow for artifacts, and the end gate that follows them.
///
/// Kept separate from `quiz_handler.dart` on purpose: that file's
/// `handleAnswer` is the boss path and is bound by Section 12's frozen POST
/// payload, so bolting retry/claim/charge logic into it would have risked
/// the contract the prompt says not to touch. Both paths still append to
/// the same `game.answers` array, which is what keeps the payload identical
/// in shape.
extension AnswerPointHandler on ChronoGame {
  /// Opens a question for an artifact the player walked into.
  void showArtifactQuestion(ArtifactComponent artifact) {
    final question = drawQuestion(exclude: artifact.lastQuestion);
    if (question == null) return; // no content for this level at all

    artifact.lastQuestion = question;
    activeArtifact = artifact;
    audioService.playArtifactGlow();
    _openQuestion(question);
  }

  /// The student has reached a shut gate with every artifact answered, and has
  /// not seen it open (normally the camera trip has already done that, the
  /// moment the last artifact was answered). Opens it now, the same way. The
  /// gate asks nothing: answering every artifact is the whole requirement.
  void openEndGate(GateComponent gate) {
    if (gate.opened || gateReveal != null) return;
    gateReveal = GateReveal(game: this, gate: gate);
  }

  /// The student has walked into the open gate. If it is the level's exit, that
  /// ends the level, after a very short moment so the hero is seen stepping in.
  /// levelComplete() is itself guarded against running twice, since reaching
  /// the exit marker can also trigger it.
  void enterEndGate(GateComponent gate) {
    if (gate.entered) return;
    gate.entered = true;
    if (gate.isLevelExit) {
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (isMounted) levelComplete();
      });
    }
    notifyState();
  }

  /// Checks, every frame, whether the student has walked into an open gate:
  /// their middle has stepped into the doorway ([GateComponent.enterX]).
  void checkGateEntered() {
    for (final gate in world.children.whereType<GateComponent>()) {
      if (!gate.opened || gate.entered) continue;
      final middle = player.position.x + player.size.x / 2;
      if (middle >= gate.enterX) enterEndGate(gate);
    }
  }

  void _openQuestion(Question question) {
    currentQuestion = question;
    questionShowing = true;
    pauseEngine();
    overlays.add('QuestionOverlay');
    requestQuestionTips();
  }

  /// Resolves an answer to an artifact question.
  ///
  /// Records the attempt in the same `answers` array boss questions use —
  /// Section 12 says to log every attempt, and de-duplicating here would
  /// silently change the POST payload's contents.
  void handleAnswerPointAnswer(String answer) {
    final question = currentQuestion;
    if (question == null) return;

    final isCorrect = answer == question.correctAnswer;
    // The overlay answers with '' when the teacher's timer for the level ran out.
    final timedOut = answer.isEmpty;

    answers.add(QuestionSnapshot(
      questionId: question.id,
      questionText: question.questionText,
      studentAnswer: answer,
      correctAnswer: question.correctAnswer,
      isCorrect: isCorrect,
      timeTaken: question.elapsedSeconds,
    ));

    final artifact = activeArtifact;
    var levelFailed = false;

    // Counted once per artifact, on its first answer, right or wrong — the end
    // gate requires engagement, not perfection (see `artifactsAnswered`). Its
    // own flag, not `attempted`: a Shield absorbs a wrong answer without
    // setting `attempted`, which would have counted the same artifact twice.
    var lastArtifactAnswered = false;
    // The very first answer to this artifact. A golden one opens its bonus portal
    // only for a right answer on this try (a wrong first try, even one a Shield
    // absorbed, or a timeout, never does).
    final firstTry = artifact != null && !artifact.counted;
    if (artifact != null && !artifact.counted) {
      artifact.counted = true;
      artifactsAnswered++;
      lastArtifactAnswered =
          artifactsTotal > 0 && artifactsAnswered == artifactsTotal;
    }

    // The streak counts every answer, wrong ones too (they end it).
    final streakBonus = noteAnswer(correct: isCorrect);

    if (isCorrect) {
      score += 10;
      if (question.elapsedSeconds < 10) score += 5;
      player.triggerCheer();
      // "WOW!" over the hero's head (or the streak's bonus). Skipped when there is
      // no hero on screen (a bare game in a test).
      if (streakBonus) audioService.playStreak();
      if (player.isMounted) {
        player.add(PraiseComponent(word: streakBonus ? '+1 KAALAMAN!' : null)
          ..position = Vector2(player.size.x / 2, -4));
      }

      if (artifact != null) {
        grantCharges(artifact.reward);
        _recordCodexEntry(artifact, question);
        artifact.claim();
        artifactsClaimed++;
        if (firstTry && artifact.golden) openGoldenPortal(artifact);
      }
    } else {
      // A wrong answer loses no HP — Section 6 is explicit. A Shield absorbs the
      // consequence entirely: no inert penalty, so the reward stays full.
      final absorbed = shieldActive;
      if (absorbed) shieldActive = false;

      if (artifact != null && !absorbed) {
        artifact.goInert();
      }
      // Running out of time costs a heart, which a wrong answer does not. A
      // Shield absorbs it, the same as it absorbs everything else here.
      if (timedOut && !absorbed) levelFailed = loseLife();
    }

    activeArtifact = null;
    currentQuestion = null;
    overlays.remove('QuestionOverlay');
    questionShowing = false;
    // The last heart failed the level, which has already stopped the game.
    if (!levelFailed) {
      if (lastArtifactAnswered) startGateReveal();
      resumeEngine();
    }
    notifyState();
  }

  /// The last artifact is answered: show the end gate opening, then go back to
  /// the student (gate_reveal.dart). Nothing happens when the level has no end
  /// gate to show.
  void startGateReveal() {
    if (levelEnded || gateReveal != null) return;
    for (final gate in world.children.whereType<GateComponent>()) {
      if (gate.isLevelExit && gate.isBlocking) {
        openEndGate(gate);
        return;
      }
    }
  }

  void _recordCodexEntry(ArtifactComponent artifact, Question question) {
    StorageService.saveCodexEntry(
      CodexEntry(
        eraId: currentEra,
        questionId: question.id,
        artifactSprite: artifact.spriteIndex,
        questionText: question.questionText,
        // Questions without an explanation teach with their answer instead.
        blurb: question.explanation.isNotEmpty
            ? question.explanation
            : 'Tamang sagot: ${question.correctText}',
        claimedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  /// Adds [amount] charges, up to the full bar (what the HUD shows is what there is).
  void grantCharges(int amount) {
    kaalaman =
        (kaalaman + amount).clamp(0, CombatConstants.kaalamanDisplayMax);
    notifyState();
  }
}
