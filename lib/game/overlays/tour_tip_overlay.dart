import 'package:flame/components.dart' show PositionComponent;
import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../widgets/tour_bubble.dart';

/// Which on-screen control a tip points at and waits for. The tip closes by itself when
/// the student really uses that control.
enum TourControl { none, move, jump, attack }

/// One in-level tip: a speech bubble with a short title and one line.
class TourTip {
  final String id;
  final String title;
  final String body;

  /// A line under the body (e.g. "Try it now!").
  final String? hint;

  /// A control to point at and wait for. [TourControl.none] means the tip is about a
  /// thing in the level (see [follow]) and the game waits behind it until "Got it".
  final TourControl control;

  /// The thing in the level to point at, looked up when the tip is about to show (null
  /// until it exists). The tip waits until it is on screen.
  final PositionComponent? Function()? follow;

  /// A widget on the HUD or the question card to point at (see TourKeys). The tip waits
  /// until that widget is on screen.
  final Key? hudKey;

  const TourTip({
    required this.id,
    required this.title,
    required this.body,
    this.hint,
    this.control = TourControl.none,
    this.follow,
    this.hudKey,
  });

  /// True when the student has to do something, so the level keeps running.
  bool get waitsForAction => control != TourControl.none;
}

/// The tip on screen. A control tip leaves the game running and shows no "Got it": it
/// closes when the student jumps or attacks (Skip is there if they would rather not). Any
/// other tip pauses the game behind it until "Got it". Nothing is dimmed, and touches
/// outside the bubble reach the level.
class TourTipWidget extends StatelessWidget {
  final TourTip tip;

  /// Where the thing the tip points at is on this overlay, or null.
  final Rect? target;
  final VoidCallback onClose;

  static const Key gotItKey = Key('tour_tip_got_it');
  static const Key skipKey = Key('tour_tip_skip');

  const TourTipWidget({
    super.key,
    required this.tip,
    required this.target,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final waits = tip.waitsForAction;
    return TourBubble(
      title: tip.title,
      body: tip.body,
      hint: tip.hint,
      target: target,
      actionLabel: waits ? null : T('Gets ko'),
      onAction: onClose,
      actionKey: gotItKey,
      skipLabel: waits ? T('Laktawan') : null,
      onSkip: onClose,
      skipKey: skipKey,
    );
  }
}
