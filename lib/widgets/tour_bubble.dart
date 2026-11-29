import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants.dart';

/// A speech bubble for the tours. When it has a [target] (a rectangle in this overlay's
/// own coordinates) a gold ring pulses around that thing, and the bubble sits above or
/// below it with a pointer reaching toward it. Without a target it floats at the top.
///
/// Nothing is dimmed and empty areas let touches through, so the screen underneath
/// (the menu, or the running level) can still be used. The ring never blocks a touch.
/// [onTargetTap] hears a tap on the target without taking it from the control underneath.
class TourBubble extends StatefulWidget {
  final String title;
  final String body;

  /// A line under the body in a quieter style, e.g. "Try it now!".
  final String? hint;
  final Rect? target;

  /// The gold button. Left out when the student has to do the thing instead.
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;
  final String? skipLabel;
  final VoidCallback? onSkip;
  final Key? skipKey;

  /// e.g. "2/4", shown next to the gold button.
  final String? progress;
  final VoidCallback? onTargetTap;

  const TourBubble({
    super.key,
    required this.title,
    required this.body,
    this.hint,
    this.target,
    this.actionLabel,
    this.onAction,
    this.actionKey,
    this.skipLabel,
    this.onSkip,
    this.skipKey,
    this.progress,
    this.onTargetTap,
  });

  /// The key of the pulsing ring, for tests.
  static const Key ringKey = Key('tour_bubble_ring');

  @override
  State<TourBubble> createState() => _TourBubbleState();
}

class _TourBubbleState extends State<TourBubble>
    with SingleTickerProviderStateMixin {
  // Where the current press on the target began (null when no press is going on).
  Offset? _downAt;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  static const double _maxWidth = 260;
  static const double _gap = 12;
  // Rough height of a bubble, to decide whether it fits above or below the target.
  static const double _estimatedHeight = 140;
  static const Color _bubble = Color(0xFFFFFAF0);
  static const Color _ink = Color(0xFF2A1A0E);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (still) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final h = constraints.maxHeight;
      final width = _maxWidth.clamp(0.0, w - 24).toDouble();
      final target = widget.target;

      // A target that fills most of the screen gets no ring and no pointer: the
      // bubble just floats at the top.
      final huge = target != null &&
          target.width * target.height > w * h * 0.5;
      final pointAt = (target == null || huge) ? null : target;

      final children = <Widget>[];
      var left = (w - width) / 2;
      double? top = 56;
      double? bottom;
      var tailUp = false;
      double? tailX;

      // A tap on the target is heard (and still reaches the control under it), also when
      // the target is too big to get a ring: the era picture, for one.
      if (target != null && widget.onTargetTap != null) {
        children.add(Positioned.fromRect(
          rect: target,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => _downAt = e.position,
            onPointerUp: (e) {
              final start = _downAt;
              _downAt = null;
              // A tap, not a drag: a swipe across the era picture must not count as choosing it.
              if (start != null && (e.position - start).distance < 16) {
                widget.onTargetTap!();
              }
            },
            child: const SizedBox.expand(),
          ),
        ));
      }

      if (pointAt != null) {
        final ring = pointAt.inflate(6);
        children.add(Positioned.fromRect(
          rect: ring,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => Opacity(
                opacity: 0.55 + 0.45 * _pulse.value,
                child: Container(
                  key: TourBubble.ringKey,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.accent, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.45),
                        blurRadius: 8 + 6 * _pulse.value,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
        final fitsBelow = ring.bottom + _gap + _estimatedHeight <= h;
        final fitsAbove = ring.top - _gap - _estimatedHeight >= 0;
        // Below the target when it is in the upper half, above it otherwise; the other
        // side if the preferred one has no room; neither: float at the top, no pointer.
        final preferBelow = pointAt.center.dy < h / 2;
        final bool? below = preferBelow
            ? (fitsBelow ? true : (fitsAbove ? false : null))
            : (fitsAbove ? false : (fitsBelow ? true : null));
        if (below != null) {
          left = (pointAt.center.dx - width / 2).clamp(12.0, w - width - 12.0).toDouble();
          tailX = (pointAt.center.dx - left).clamp(18.0, width - 18.0).toDouble();
          if (below) {
            top = ring.bottom + _gap;
            bottom = null;
            tailUp = true;
          } else {
            top = null;
            bottom = h - ring.top + _gap;
            tailUp = false;
          }
        }
      }

      final box = Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(
          color: _bubble,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.primaryDark, width: 2),
          boxShadow: const [
            BoxShadow(color: Colors.black38, offset: Offset(0, 3)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.body,
              style: GoogleFonts.poppins(fontSize: 12, height: 1.35, color: _ink),
            ),
            if (widget.hint != null) ...[
              const SizedBox(height: 4),
              Text(
                widget.hint!,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF8A5A00),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (widget.skipLabel != null)
                  // Flexible, so a long word in either language can never overflow the row.
                  Flexible(
                    child: GestureDetector(
                      key: widget.skipKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onSkip,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Text(
                          widget.skipLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                if (widget.progress != null) ...[
                  Text(
                    widget.progress!,
                    style: GoogleFonts.poppins(fontSize: 10, color: _ink),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.actionLabel != null)
                  GestureDetector(
                    key: widget.actionKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onAction,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.primaryDark, width: 2),
                      ),
                      child: Text(
                        widget.actionLabel!,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );

      Widget column = box;
      if (tailX != null) {
        final tail = Padding(
          padding: EdgeInsets.only(left: tailX - 9),
          child: CustomPaint(
            size: const Size(18, 11),
            painter: _TailPainter(up: tailUp),
          ),
        );
        column = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: tailUp ? [tail, box] : [box, tail],
        );
      }

      // A Material above the texts: in the app's overlay there is none, and plain texts
      // would show the yellow "missing Material" underline.
      children.add(Positioned(
        left: left,
        top: top,
        bottom: bottom,
        width: width,
        child: Material(type: MaterialType.transparency, child: column),
      ));
      return Stack(children: children);
    });
  }
}

/// A small pointer: flat edge against the bubble, apex toward the target.
class _TailPainter extends CustomPainter {
  final bool up;
  _TailPainter({required this.up});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (up) {
      path
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = _TourBubbleState._bubble);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.primaryDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _TailPainter oldDelegate) => oldDelegate.up != up;
}
