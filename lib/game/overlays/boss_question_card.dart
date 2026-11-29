import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../models/question.dart';
import '../boss_plan.dart';
import 'answer_feedback.dart';
import 'question_layout.dart';
import 'question_widgets.dart';
import '../../core/app_language.dart';

/// The question card of the boss fight: compact, at the top centre of the screen, so the hero,
/// the boss and the attack flying between them stay in view. The bar is the attack's flight:
/// when it is empty the attack has arrived.
///
/// Purely presentational. QuestionOverlayWidget feeds it from the boss and takes the taps.
/// Only the card takes touches; the rest of the screen stays the game's.
class BossQuestionCard extends StatelessWidget {
  static const cardKey = ValueKey('boss-question-card');
  static const freezeKey = ValueKey('boss-freeze');
  static const fiftyKey = ValueKey('boss-fifty');

  /// Space kept free above the card for the boss's name and health bar.
  static const double topInset = 58;

  /// The card of a short question never reaches lower than this share of the screen: below it
  /// stand the boss's head and the attack.
  static const double lowestShare = 0.62;

  /// A long question (the lessons' PISA-type questions run to 60 words and more) would have to be
  /// drawn at half size to fit, too small to read. So the card takes more room as the words
  /// grow: from [roomFromWords] to [roomToWords] on the card it goes smoothly from the normal
  /// card to the roomiest one, which hides the boss's lower half and the attack but stays
  /// readable (the bar in its header still shows the attack's flight).
  static const int roomFromWords = 40;
  static const int roomToWords = 70;
  static const double roomiestShare = 0.72;
  static const double normalWidthShare = 0.56;
  static const double roomiestWidthShare = 0.75;

  /// How low the card may reach and how wide it is, as shares of the screen, for [question].
  static ({double heightShare, double widthShare}) roomFor(Question question) {
    final words = BossPlan.cardWords(question);
    final t = ((words - roomFromWords) / (roomToWords - roomFromWords)).clamp(0.0, 1.0);
    return (
      heightShare: lowestShare + (roomiestShare - lowestShare) * t,
      widthShare: normalWidthShare + (roomiestWidthShare - normalWidthShare) * t,
    );
  }

  final Question question;

  /// "Phase 2 · 12 s".
  final String phaseTag;

  /// The share of the time left (1 to 0), the whole seconds left, and whether Time Freeze holds it.
  final double fraction;
  final int secondsLeft;
  final bool frozen;

  final bool answered;
  final String? selectedAnswer;

  /// The option the student picked with a first tap and has not confirmed yet (or null).
  final String? pickedAnswer;

  final int timeFreezeCount;
  final VoidCallback? onTimeFreeze;

  /// Whole seconds of Time Freeze left while it holds the clock, and whether it was already used
  /// on this question (one use each).
  final int freezeSecondsLeft;
  final bool freezeUsed;

  /// 50/50: how many are left, what to do, and the option labels it has hidden.
  final int fiftyFiftyCount;
  final VoidCallback? onFiftyFifty;
  final List<String> hiddenOptions;

  final void Function(String label) onAnswer;

  /// After the hit has landed the card shows why (the right answer and its explanation) and
  /// waits for the student to tap SUSUNOD ([onContinue]) before the next round starts.
  final bool explaining;
  final VoidCallback? onContinue;

  const BossQuestionCard({
    super.key,
    required this.question,
    required this.phaseTag,
    required this.fraction,
    required this.secondsLeft,
    required this.frozen,
    required this.answered,
    required this.selectedAnswer,
    required this.timeFreezeCount,
    required this.onAnswer,
    this.pickedAnswer,
    this.onTimeFreeze,
    this.freezeSecondsLeft = 0,
    this.freezeUsed = false,
    this.fiftyFiftyCount = 0,
    this.onFiftyFifty,
    this.hiddenOptions = const [],
    this.explaining = false,
    this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenH = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final screenW = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        const layout = QuestionLayout.bossTop;
        final room = roomFor(question);
        // The normal card stops at its own widest; a card given more room may grow with the screen.
        final widest = room.widthShare > normalWidthShare ? layout.maxWidth * 1.5 : layout.maxWidth;
        final width = math.max(260.0, math.min(widest, screenW * room.widthShare));
        final maxHeight = math.max(80.0, screenH * room.heightShare - topInset);
        // On a tablet the card is enlarged as one piece, up to its own width share of the
        // screen (56% for a normal question). Its height still stops at maxHeight (the
        // FittedBox scales it down to fit), so it never grows over the boss and the attack.
        // A phone gets 1 and is exactly as before.
        final grow = QuestionLayout.growthFor(
          screenHeight: screenH,
          availableWidth: screenW * room.widthShare,
          availableHeight: double.infinity,
          cardWidth: width,
          maxGrowth: 1.5,
        );
        final card = SizedBox(width: width, child: _card(layout));
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: topInset),
            child: grow > 1.001
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: width * grow,
                      maxWidth: width * grow,
                      maxHeight: maxHeight,
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      alignment: Alignment.topCenter,
                      child: card,
                    ),
                  )
                : ConstrainedBox(
                    constraints:
                        BoxConstraints(maxWidth: screenW, maxHeight: maxHeight),
                    // A long question or a large system font scales the card down instead of
                    // letting it grow over the boss. Taps still land: hit-testing follows it.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: card,
                    ),
                  ),
          ),
        );
      },
    );
  }

  bool get _correct => selectedAnswer == question.correctAnswer;

  Widget _card(QuestionLayout layout) {
    return Container(
      key: cardKey,
      padding: EdgeInsets.all(layout.padding),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.97),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        boxShadow: const [
          BoxShadow(
              color: AppColors.primaryDark,
              offset: Offset(4, 4),
              blurRadius: 0),
        ],
        border: const Border.fromBorderSide(
          BorderSide(color: AppColors.primaryDark, width: 2.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(),
          SizedBox(height: layout.headerGap),
          if (explaining) ...[
            Text(
              TF('Tamang sagot: {a}) {t}', {'a': question.correctAnswer, 't': question.correctText}),
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: layout.questionFontSize,
                color: AppColors.textPrimary,
                height: 1.3,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: layout.questionGap),
            ExplanationPanel(
              question: question,
              correct: _correct,
              onContinue: onContinue ?? () {},
              layout: layout,
            ),
          ] else ...[
            Text(
              question.questionText,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: layout.questionFontSize,
                color: AppColors.textPrimary,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: layout.questionGap),
            _options(layout),
          ],
        ],
      ),
    );
  }

  /// Phase and time on the left and right; after answering, the TAMA!/MALI! badge takes the
  /// middle, so the header does not change height.
  Widget _header() {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primaryDark,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.accent, width: 1.5),
              ),
              child: Text(
                phaseTag,
                style: GoogleFonts.poppins(
                    fontSize: 9, height: 1.3, color: Colors.white),
              ),
            ),
            const Spacer(),
            CountdownBar(
                fraction: fraction, secondsLeft: secondsLeft, frozen: frozen),
            const SizedBox(width: 8),
            _freezeButton(),
            const SizedBox(width: 6),
            _fiftyButton(),
          ],
        ),
        if (answered) AnswerFeedbackBadge(correct: _correct),
      ],
    );
  }

  Widget _freezeButton() {
    final usable = !answered && !frozen && !freezeUsed && timeFreezeCount > 0;
    return GestureDetector(
      key: freezeKey,
      onTap: usable ? onTimeFreeze : null,
      child: Opacity(
        opacity: usable ? 1 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
                color: usable ? AppColors.accent : AppColors.border,
                width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.ac_unit, size: 13, color: AppColors.info),
              const SizedBox(width: 3),
              Text(
                frozen ? '${freezeSecondsLeft}s' : '×$timeFreezeCount',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fiftyButton() {
    final usable = !answered &&
        fiftyFiftyCount > 0 &&
        hiddenOptions.isEmpty &&
        question.options.length >= 4;
    return GestureDetector(
      key: fiftyKey,
      onTap: usable ? onFiftyFifty : null,
      child: Opacity(
        opacity: usable ? 1 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
                color: usable ? AppColors.accent : AppColors.border, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.filter_2, size: 13, color: AppColors.info),
              const SizedBox(width: 3),
              Text(
                '×$fiftyFiftyCount',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _options(QuestionLayout layout) {
    Widget cell(QuestionOption option) {
      if (hiddenOptions.contains(option.label)) {
        // Hidden by 50/50: the place stays, so the card does not change shape.
        return Opacity(
          opacity: 0,
          child: IgnorePointer(
            child: AnswerButton(
              option: option,
              state: AnswerState.neutral,
              selected: false,
              layout: layout,
              onTap: () {},
            ),
          ),
        );
      }
      var state = AnswerState.neutral;
      if (answered) {
        if (option.label == question.correctAnswer) {
          state = AnswerState.correct;
        } else if (option.label == selectedAnswer) {
          state = AnswerState.wrong;
        }
      }
      return AnswerButton(
        option: option,
        state: state,
        selected: answered && option.label == selectedAnswer,
        picked: !answered && pickedAnswer == option.label,
        layout: layout,
        onTap: () => onAnswer(option.label),
      );
    }

    // Two columns, read down: A over B on the left, C over D on the right.
    final options = question.options;
    final rows = (options.length + 1) ~/ 2;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: layout.optionHeight),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cell(options[i])),
                  const SizedBox(width: 8),
                  Expanded(
                    child: i + rows < options.length
                        ? cell(options[i + rows])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
