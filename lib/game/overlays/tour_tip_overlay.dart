import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_language.dart';
import '../../core/constants.dart';

/// One in-level tip: a speech bubble with a short title and one line.
class TourTip {
  final String id;
  final String title;
  final String body;

  const TourTip({required this.id, required this.title, required this.body});
}

/// Speech-bubble tip shown at the top of the level. The game is paused behind it
/// until the student taps "Got it", so the tip is read before anything else happens.
/// Not a dark card: the level stays visible underneath.
class TourTipWidget extends StatelessWidget {
  final String title;
  final String body;
  final VoidCallback onGotIt;

  static const Key gotItKey = Key('tour_tip_got_it');

  const TourTipWidget({
    super.key,
    required this.title,
    required this.body,
    required this.onGotIt,
  });

  static const Color _bubble = Color(0xFFFFFAF0);
  static const Color _ink = Color(0xFF2A1A0E);

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 330),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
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
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        key: gotItKey,
                        behavior: HitTestBehavior.opaque,
                        onTap: onGotIt,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: AppColors.primaryDark, width: 2),
                          ),
                          child: Text(
                            T('Gets ko'),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // the pointer: a small triangle that points down from the bubble
              CustomPaint(
                size: const Size(16, 9),
                painter: _TailPainter(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = TourTipWidget._bubble);
    final edge = Paint()
      ..color = AppColors.primaryDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(Offset.zero, Offset(size.width / 2, size.height), edge);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width / 2, size.height), edge);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
