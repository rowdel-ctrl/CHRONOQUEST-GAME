import 'package:flutter/widgets.dart';

/// Keys on the HUD and the question card, so the in-level tour tips can point at them.
class TourKeys {
  TourKeys._();

  static const hearts = ValueKey('tour_hud_hearts');
  static const kaalaman = ValueKey('tour_hud_kaalaman');
  static const artifacts = ValueKey('tour_hud_artifacts');
  static const stats = ValueKey('tour_hud_stats');
  static const pause = ValueKey('tour_hud_pause');

  static const qAnswers = ValueKey('tour_q_answers');
  static const qTimer = ValueKey('tour_q_timer');
  static const qPowerups = ValueKey('tour_q_powerups');
}
