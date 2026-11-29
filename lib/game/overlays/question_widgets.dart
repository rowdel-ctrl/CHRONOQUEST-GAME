import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../models/question.dart';
import '../../widgets/game_ui.dart';
import 'answer_feedback.dart';
import 'question_layout.dart';
import '../../core/app_language.dart';

/// Seconds spent on the current question; turns red after 15 s.
class TimerChip extends StatelessWidget {
  final int seconds;
  const TimerChip({super.key, required this.seconds});

  @override
  Widget build(BuildContext context) {
    final late = seconds > 15;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: late
            ? AppColors.danger.withValues(alpha: 0.2)
            : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: late ? AppColors.danger : AppColors.primaryDark,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.timer_outlined,
            size: 14,
            color: late ? AppColors.danger : AppColors.textMuted,
          ),
          const SizedBox(width: 4),
          Text(
            '${seconds}s',
            style: GoogleFonts.poppins(
              fontSize: 10,
              height: 1.4,
              color: late ? AppColors.danger : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The boss question's clock: a bar that empties, the seconds left, and a
/// snowflake while Time Freeze holds it. Red in the last five seconds.
class CountdownBar extends StatelessWidget {
  static const barKey = ValueKey('countdown-bar');

  final double fraction;
  final int secondsLeft;
  final bool frozen;
  const CountdownBar({
    super.key,
    required this.fraction,
    required this.secondsLeft,
    required this.frozen,
  });

  @override
  Widget build(BuildContext context) {
    final low = !frozen && secondsLeft <= 5;
    final color = frozen
        ? AppColors.accent
        : low
            ? AppColors.danger
            : AppColors.success;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(frozen ? Icons.ac_unit : Icons.timer_outlined, size: 14, color: color),
        const SizedBox(width: 6),
        SizedBox(
          width: 110,
          height: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              border: Border.all(color: AppColors.primaryDark, width: 2),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                key: barKey,
                widthFactor: fraction.clamp(0.0, 1.0),
                // Without a height the empty ColoredBox is 0 high and the bar never shows.
                heightFactor: 1,
                child: ColoredBox(color: color),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${secondsLeft}s',
          style: GoogleFonts.poppins(fontSize: 10, height: 1.4, color: color),
        ),
      ],
    );
  }
}

/// One option in the question overlay's 2×2 answer grid.
class AnswerButton extends StatelessWidget {
  final QuestionOption option;
  final AnswerState state;
  final bool selected;

  /// The student's first tap: this option is picked but not locked in yet. A second tap on it
  /// answers; a tap on another option moves the pick (QuestionOverlayWidget keeps the rule).
  final bool picked;
  final VoidCallback onTap;
  final QuestionLayout layout;

  const AnswerButton({
    super.key,
    required this.option,
    required this.state,
    required this.selected,
    required this.onTap,
    this.picked = false,
    this.layout = QuestionLayout.regular,
  });

  @override
  Widget build(BuildContext context) {
    Color buttonColor = AppColors.surface;
    Color borderColor = AppColors.border;
    if (state == AnswerState.correct) {
      buttonColor = AppColors.success.withValues(alpha: 0.15);
      borderColor = AppColors.success;
    } else if (state == AnswerState.wrong) {
      buttonColor = AppColors.danger.withValues(alpha: 0.15);
      borderColor = AppColors.danger;
    } else if (picked) {
      buttonColor = AppColors.accent.withValues(alpha: 0.22);
      borderColor = AppColors.accent;
    }

    return Semantics(
      button: true,
      label: picked
          ? TF('Sagot {l}: {t}. Piliin ulit para i-confirm.', {'l': option.label, 't': option.text})
          : TF('Sagot {l}: {t}', {'l': option.label, 't': option.text}),
      selected: selected || picked,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: BoxConstraints(minHeight: layout.optionHeight),
          decoration: BoxDecoration(
            color: buttonColor,
            border: Border.all(color: borderColor, width: 2.5),
            borderRadius: BorderRadius.circular(4),
          ),
          // The answer reads from the left like the question: lines that all start at the same
          // place are easier to read than centred ones.
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          // The mark hangs on the button's top-right corner, over the border, so it
          // never covers the text. The stack is as wide as the button (the text
          // wrapper takes the full width), so the corner is the button's, not the
          // end of a short answer. The text is never cut: a long answer makes its
          // button (and its row) taller, and QuestionCard scales the whole card down
          // if that no longer fits.
          child: Stack(
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: double.infinity,
                child: Text(
                  '${option.label}) ${option.text}',
                  textAlign: TextAlign.left,
                  style: GoogleFonts.poppins(
                    fontSize: layout.optionFontSize,
                    color: AppColors.textPrimary,
                    fontWeight: state == AnswerState.correct
                        ? FontWeight.bold
                        : FontWeight.w500,
                  ),
                ),
              ),
              Positioned(
                top: -15,
                right: -14,
                child: picked ? const PickedTag() : AnswerMark(state: state),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown inline after a wrong answer (and after any boss answer) so the player sees *why*
/// before the game moves on. They tap Continue when ready, rather than it auto-advancing.
class ExplanationPanel extends StatelessWidget {
  final Question question;
  final VoidCallback onContinue;
  final QuestionLayout layout;

  /// A right answer tints the panel green, a wrong one (or a timeout) red.
  final bool correct;

  const ExplanationPanel({
    super.key,
    required this.question,
    required this.onContinue,
    this.layout = QuestionLayout.regular,
    this.correct = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = correct ? AppColors.success : AppColors.danger;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(layout.explanationPadding),
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_outline, size: 18, color: AppColors.accent),
              SizedBox(width: 6),
              Text(
                T('Paliwanag'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            question.explanation.isNotEmpty
                ? question.explanation
                : TF('Ang tamang sagot ay {a}. {t}', {'a': question.correctAnswer, 't': question.correctText}),
            style: TextStyle(
              fontSize: layout.explanationFontSize,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
          SizedBox(height: layout.explanationGap),
          GameButton(
            label: T('SUSUNOD'),
            fontSize: 11,
            minHeight: layout.buttonMinHeight,
            width: double.infinity,
            onPressed: onContinue,
          ),
        ],
      ),
    );
  }
}

class PowerupButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;
  final bool enabled;
  final QuestionLayout layout;

  const PowerupButton({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
    required this.enabled,
    this.layout = QuestionLayout.regular,
  });

  @override
  Widget build(BuildContext context) {
    final isUsable = enabled && count > 0;
    return GestureDetector(
      onTap: isUsable ? onTap : null,
      child: Opacity(
        opacity: isUsable ? 1.0 : 0.4,
        child: Container(
          constraints:
              BoxConstraints(minHeight: layout.powerupMinHeight, minWidth: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isUsable ? AppColors.accent : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppColors.accent),
              const SizedBox(width: 4),
              Text(
                '$label ×$count',
                style: const TextStyle(
                  fontSize: 11,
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
}
