import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../models/question.dart';
import 'answer_feedback.dart';
import 'question_layout.dart';
import 'question_widgets.dart';
import 'tour_keys.dart';
import '../../core/app_language.dart';

/// The quiz card: header chips, question text, 2×2 answer grid, and either the
/// power-up buttons or, after a wrong answer, the explanation.
///
/// Purely presentational. QuestionOverlayWidget owns the timer, the tap logic
/// and the power-up state and hands them in, which is what lets the layout be
/// tested at phone sizes without a running game.
class QuestionCard extends StatelessWidget {
  /// Key on the decorated card itself, so tests can measure it.
  static const cardKey = ValueKey('question-card');

  final Question question;
  final int secondsElapsed;
  final bool answered;

  /// The option the student picked with a first tap and has not confirmed yet (or null).
  final String? pickedAnswer;
  final String? selectedAnswer;

  /// Option labels hidden by the 50/50 power-up.
  final List<String> hiddenOptions;

  /// False during the boss fight, which shows only Time Freeze instead.
  final bool showPowerups;

  /// Set when the question has a countdown (the boss fight, or a level where
  /// the teacher set a timer): the share of the countdown left (1 to 0), the
  /// whole seconds left, and whether Time Freeze is holding it. Null means an
  /// untimed question, with the count-up chip.
  final double? countdownFraction;
  final int countdownSeconds;
  final bool countdownFrozen;
  final int timeFreezeCount;
  final VoidCallback? onTimeFreeze;
  final int fiftyFiftyCount;
  final int shieldCount;
  final bool shieldActive;

  final void Function(String label) onAnswer;
  final VoidCallback onContinue;
  final VoidCallback onFiftyFifty;
  final VoidCallback onShield;

  const QuestionCard({
    super.key,
    required this.question,
    required this.secondsElapsed,
    required this.answered,
    this.pickedAnswer,
    required this.selectedAnswer,
    required this.hiddenOptions,
    required this.showPowerups,
    required this.fiftyFiftyCount,
    required this.shieldCount,
    required this.shieldActive,
    required this.onAnswer,
    required this.onContinue,
    required this.onFiftyFifty,
    required this.onShield,
    this.countdownFraction,
    this.countdownSeconds = 0,
    this.countdownFrozen = false,
    this.timeFreezeCount = 0,
    this.onTimeFreeze,
  });

  /// Whether the question has a countdown.
  bool get _timed => countdownFraction != null;

  bool get _wrongAnswerShowing =>
      answered && selectedAnswer != question.correctAnswer;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = QuestionLayout.forHeight(constraints.maxHeight);
        final width = math.min(
          layout.maxWidth,
          constraints.maxWidth - layout.margin.horizontal,
        );
        final availableHeight = constraints.maxHeight - layout.margin.vertical;
        final grow = QuestionLayout.growthFor(
          screenHeight: constraints.maxHeight,
          availableWidth: constraints.maxWidth - layout.margin.horizontal,
          availableHeight: availableHeight,
          cardWidth: width,
        );
        final card = SizedBox(width: width, child: _card(layout));
        return Padding(
          padding: layout.margin,
          // The compact layout is sized for a typical question, but a long
          // explanation or a large system font can still make the card taller
          // than the screen. Scaling it down uniformly keeps every option
          // and the Continue button on screen (a scrolling card left C and D
          // below the fold with the timer running). On a phone it never scales
          // up. On a tablet the card is first enlarged ([grow], see
          // QuestionLayout.growthFor): the box is `width * grow` wide and the
          // FittedBox draws the card as large as fits in it, so a long
          // explanation still shrinks it to fit the height. Taps still land:
          // hit-testing follows the transform.
          child: grow > 1.001
              ? ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: width * grow,
                    maxWidth: width * grow,
                    maxHeight: availableHeight,
                  ),
                  child: FittedBox(fit: BoxFit.contain, child: card),
                )
              : FittedBox(fit: BoxFit.scaleDown, child: card),
        );
      },
    );
  }

  Widget _card(QuestionLayout layout) {
    return Container(
      key: cardKey,
      padding: EdgeInsets.all(layout.padding),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(6)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark,
            offset: Offset(6, 6),
            blurRadius: 0,
          ),
        ],
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.primaryDark, width: 3),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(),
          SizedBox(height: layout.headerGap),
          Text(
            question.questionText,
            // Left-aligned: a long question centred starts every line in a different place and
            // is hard to read (the user, on the tablet, 2026-11-28).
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: layout.questionFontSize,
              color: AppColors.textPrimary,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: layout.questionGap),
          _options(layout),
          SizedBox(height: layout.optionsGap),
          if (_wrongAnswerShowing)
            ExplanationPanel(
              question: question,
              onContinue: onContinue,
              layout: layout,
            )
          else if (showPowerups)
            _powerups(layout)
          else if (_timed)
            _bossPowerups(layout),
        ],
      ),
    );
  }

  /// The TAMA!/MALI! badge sits centred on top of the header row so answering
  /// doesn't shift the card's layout.
  Widget _header() {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primaryDark,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.accent, width: 2),
              ),
              child: Text(
                T('HAMON'),
                style: GoogleFonts.poppins(
                  fontSize: 9,
                  height: 1.4,
                  color: Colors.white,
                ),
              ),
            ),
            if (_timed)
              CountdownBar(
                key: TourKeys.qTimer,
                fraction: countdownFraction!,
                secondsLeft: countdownSeconds,
                frozen: countdownFrozen,
              )
            else
              TimerChip(key: TourKeys.qTimer, seconds: secondsElapsed),
          ],
        ),
        if (answered)
          AnswerFeedbackBadge(
            correct: selectedAnswer == question.correctAnswer,
          ),
      ],
    );
  }

  Widget _options(QuestionLayout layout) {
    Widget cell(QuestionOption option) {
      if (hiddenOptions.contains(option.label)) {
        return const SizedBox.shrink();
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

    // Two columns, read down: A over B on the left, C over D on the right (with 3 options: A
    // over B, then C). A row is as tall as its taller option, so a long answer is shown whole
    // instead of ending in "...".
    final options = question.options;
    final rows = (options.length + 1) ~/ 2;
    return Column(
      key: TourKeys.qAnswers,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          ConstrainedBox(
            // A row where both options were removed (50/50) keeps its height.
            constraints: BoxConstraints(minHeight: layout.optionHeight),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cell(options[i])),
                  const SizedBox(width: 10),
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

  Widget _bossPowerups(QuestionLayout layout) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PowerupButton(
          icon: Icons.ac_unit,
          label: 'Time Freeze',
          count: timeFreezeCount,
          onTap: onTimeFreeze ?? () {},
          enabled: !answered && !countdownFrozen,
          layout: layout,
        ),
      ],
    );
  }

  Widget _powerups(QuestionLayout layout) {
    return Row(
      key: TourKeys.qPowerups,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PowerupButton(
          icon: Icons.filter_2,
          label: '50/50',
          count: fiftyFiftyCount,
          onTap: onFiftyFifty,
          // Only a question with 4 or more options: hiding two of 3 leaves the answer.
          enabled: !answered && hiddenOptions.isEmpty && question.options.length >= 4,
          layout: layout,
        ),
        const SizedBox(width: 16),
        PowerupButton(
          icon: Icons.shield,
          label: 'Shield',
          count: shieldCount,
          onTap: onShield,
          enabled: !answered && shieldCount > 0 && !shieldActive,
          layout: layout,
        ),
        // A question with a countdown (the teacher set a timer) can be frozen too,
        // not only the boss's.
        if (_timed) ...[
          const SizedBox(width: 16),
          PowerupButton(
            icon: Icons.ac_unit,
            label: 'Time Freeze',
            count: timeFreezeCount,
            onTap: onTimeFreeze ?? () {},
            enabled: !answered && !countdownFrozen,
            layout: layout,
          ),
        ],
      ],
    );
  }
}
