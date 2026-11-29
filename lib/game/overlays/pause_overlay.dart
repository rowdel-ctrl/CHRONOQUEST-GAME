import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../widgets/pixel_icon.dart';
import '../chrono_game.dart';
import '../../core/app_language.dart';

/// Pause menu overlay: one big gold play button in the middle, with Settings,
/// Ulitin (start the level again) and Umalis (leave) as small round buttons around it. Each has one word
/// under it, so what it does is never a guess.
///
/// Keeps the panel out of the picture: the level shows dimmed behind a few
/// slow rays, and the whole menu is about 170 high, which fits a sideways
/// phone's short screen without scrolling.
class PauseOverlayWidget extends StatelessWidget {
  static const playKey = ValueKey('pause-play');
  static const settingsKey = ValueKey('pause-settings');
  static const quitKey = ValueKey('pause-quit');
  static const restartKey = ValueKey('pause-restart');

  final ChronoGame game;
  final VoidCallback onQuit;

  /// Starts this level again from the beginning. Null hides the button.
  final VoidCallback? onRestart;

  /// Opens Settings over the paused level. Null hides the button, which is
  /// how the overlay behaves wherever there is no router to open it with.
  final VoidCallback? onSettings;
  const PauseOverlayWidget(
      {super.key,
      required this.game,
      required this.onQuit,
      this.onSettings,
      this.onRestart});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {}, // Block taps
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Colors.black.withValues(alpha: 0.72)),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'PAUSE',
                    style: GoogleFonts.poppins(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                      height: 1.2,
                      color: AppColors.accent,
                      shadows: const [
                        Shadow(
                            color: AppColors.primaryDark, offset: Offset(0, 3)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _PauseRow(
                          key: playKey,
                          label: T('ITULOY'),
                          color: AppColors.accent,
                          textColor: AppColors.primaryDark,
                          icon: const Icon(Icons.play_arrow_rounded,
                              size: 26, color: AppColors.primaryDark),
                          onTap: () {
                            game.overlays.remove('PauseOverlay');
                            game.resumeEngine();
                          },
                        ),
                        if (onSettings != null) ...[
                          const SizedBox(height: _rowGap),
                          _PauseRow(
                            key: settingsKey,
                            label: 'SETTINGS',
                            color: AppColors.primary,
                            textColor: AppColors.accent,
                            icon: const PixelIcon(PixelGlyph.gear,
                                size: 22, color: AppColors.accent),
                            onTap: onSettings!,
                          ),
                        ],
                        if (onRestart != null) ...[
                          const SizedBox(height: _rowGap),
                          _PauseRow(
                            key: restartKey,
                            label: T('ULITIN'),
                            color: AppColors.primary,
                            textColor: AppColors.accent,
                            icon: const PixelIcon(PixelGlyph.restart,
                                size: 22, color: AppColors.accent),
                            onTap: () => _confirmRestart(context),
                          ),
                        ],
                        const SizedBox(height: _rowGap),
                        _PauseRow(
                          key: quitKey,
                          label: T('UMALIS'),
                          color: const Color(0xFF8F2A22),
                          textColor: AppColors.accent,
                          icon: const PixelIcon(PixelGlyph.door,
                              size: 22, color: AppColors.accent),
                          onTap: () => _confirmQuit(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Asks first: a level started again loses everything done in it so far.
  void _confirmRestart(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
          side: BorderSide(color: AppColors.primaryDark, width: 3),
        ),
        title: Text(
          T('Ulitin ang Level?'),
          style: GoogleFonts.poppins(
            fontSize: 13,
            height: 1.4,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          T('Magsisimula ulit ang level na ito sa umpisa. Mawawala ang progress mo rito.'),
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('restart-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              T('Kanselahin'),
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            key: const ValueKey('restart-confirm'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              game.overlays.remove('PauseOverlay');
              // Like quitting, it does not resume the engine: the level is being torn
              // down, and a running frame could still finish or fail it.
              onRestart!();
            },
            child: Text(
              T('Ulitin'),
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmQuit(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
          side: BorderSide(color: AppColors.primaryDark, width: 3),
        ),
        title: Text(
          T('Umalis sa Level?'),
          style: GoogleFonts.poppins(
            fontSize: 13,
            height: 1.4,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          T('Mawawala ang progress mo sa level na ito kung aalis ka ngayon.'),
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              T('Kanselahin'),
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              game.overlays.remove('PauseOverlay');
              // Deliberately does NOT resume the engine: this level is being
              // torn down, and resuming restarts the game loop immediately,
              // so frames run between here and the route actually changing.
              // Those frames can reach levelComplete()/showLevelFailed(),
              // whose callbacks navigate somewhere else on top of this quit.
              onQuit();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(
              T('Umalis'),
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

// One row of the pause menu: the icon, then the word, on a button with a hard shadow.
const double _rowWidth = 236;
const double _rowHeight = 46;
const double _rowGap = 8;

class _PauseRow extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final Widget icon;
  final Color color;
  final Color textColor;

  const _PauseRow({
    super.key,
    required this.label,
    required this.onTap,
    required this.icon,
    required this.color,
    required this.textColor,
  });

  @override
  State<_PauseRow> createState() => _PauseRowState();
}

class _PauseRowState extends State<_PauseRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: _rowWidth,
            height: _rowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.primaryDark, width: 3),
              boxShadow: const [
                BoxShadow(color: AppColors.primaryDark, offset: Offset(0, 3)),
              ],
            ),
            child: Row(
              children: [
                SizedBox(width: 28, child: Center(child: widget.icon)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      height: 1.2,
                      color: widget.textColor,
                    ),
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
