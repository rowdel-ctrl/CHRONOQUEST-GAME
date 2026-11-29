import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/app_language.dart';
import '../core/constants.dart';
import '../services/storage_service.dart';

/// One step of the menu tour: a speech bubble on one screen, pointing at one control.
class MenuTourStep {
  /// The route name the step belongs to: 'character-selection', 'era-selection', 'level-select'.
  final String screen;

  /// Which control on that screen, by the name the screen gives its anchor in [MenuTourHost.targets].
  final String target;
  final String title;
  final String body;

  const MenuTourStep({
    required this.screen,
    required this.target,
    required this.title,
    required this.body,
  });
}

/// The menu tour, in order. Each step shows once, on its screen, the first time the
/// student is there. The student moves on by tapping Next (or Skip ends the whole tour).
/// Texts are in Tagalog and go through T(), so English mode gets the English.
List<MenuTourStep> menuTourSteps() => [
      MenuTourStep(
        screen: 'character-selection',
        target: 'choose',
        title: T('Pumili ng bayani'),
        body: T('Pindutin ang PILIIN para laruin gamit ang bayani mo.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'shop',
        title: T('Ang tindahan'),
        body: T('Gumastos ng barya dito para sa mga bagong bayani at power-up.'),
      ),
      MenuTourStep(
        screen: 'era-selection',
        target: 'stage',
        title: T('Pumili ng panahon'),
        body: T('Pindutin ang isang panahon, saka pumili ng level.'),
      ),
      MenuTourStep(
        screen: 'level-select',
        target: 'level1',
        title: T('Pumili ng level'),
        body: T('Pindutin ang level para laruin. Kapag natapos mo ang isa, bubukas ang susunod.'),
      ),
    ];

/// Keys of the menu tour buttons, for the tests.
const Key menuTourNextKey = Key('menu_tour_next');
const Key menuTourSkipKey = Key('menu_tour_skip');

/// Wraps one menu screen. When the tour is on a step for this screen, it shows that
/// step's speech bubble over the control it names. [targets] maps each step's target
/// name to the Key of the control on this screen.
class MenuTourHost extends StatefulWidget {
  final String screen;
  final Map<String, Key> targets;
  final Widget child;

  /// Where the tour step is kept. Defaults to the phone's storage; tests pass their own.
  final int Function()? readStep;
  final Future<void> Function(int step)? saveStep;

  const MenuTourHost({
    super.key,
    required this.screen,
    required this.targets,
    required this.child,
    this.readStep,
    this.saveStep,
  });

  @override
  State<MenuTourHost> createState() => _MenuTourHostState();
}

class _MenuTourHostState extends State<MenuTourHost> {
  OverlayEntry? _entry;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  /// Shows the current step if it belongs to this screen. A control that is not laid
  /// out yet is looked for again a few times (the screen may still be loading).
  void _offer() {
    if (!mounted || _entry != null) return;
    final steps = menuTourSteps();
    final index = _readStep();
    if (index < 0 || index >= steps.length) return;
    final step = steps[index];
    if (step.screen != widget.screen) return;

    final key = widget.targets[step.target];
    final box = key == null ? null : findRenderBoxByKey(context as Element, key);
    if (box == null) {
      if (_tries++ < 10) {
        Future<void>.delayed(const Duration(milliseconds: 300), _offer);
      }
      return;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    _entry = OverlayEntry(
      builder: (_) => _MenuTourBubble(
        step: step,
        index: index,
        count: steps.length,
        target: rect,
        onNext: _next,
        onSkip: _skip,
      ),
    );
    Overlay.of(context).insert(_entry!);
  }

  int _readStep() => widget.readStep?.call() ?? StorageService.getMenuTourStep();

  Future<void> _saveStep(int step) =>
      widget.saveStep?.call(step) ?? StorageService.setMenuTourStep(step);

  void _next() {
    final index = _readStep();
    _close();
    _saveStep(index + 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  void _skip() {
    _close();
    _saveStep(menuTourSteps().length);
  }

  void _close() {
    _entry?.remove();
    _entry = null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The first laid-out box in the subtree of [root] that has [key], or null.
RenderBox? findRenderBoxByKey(Element root, Key key) {
  RenderBox? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget.key == key) {
      final ro = element.renderObject;
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        found = ro;
        return;
      }
    }
    element.visitChildren(visit);
  }

  visit(root);
  return found;
}

/// The bubble itself: above the control when the control is in the lower half of the
/// screen, below it otherwise. The pointer reaches toward the control.
class _MenuTourBubble extends StatelessWidget {
  final MenuTourStep step;
  final int index;
  final int count;
  final Rect target;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  const _MenuTourBubble({
    required this.step,
    required this.index,
    required this.count,
    required this.target,
    required this.onNext,
    required this.onSkip,
  });

  static const double _width = 260;
  static const double _gap = 10;
  static const Color _bubble = Color(0xFFFFFAF0);
  static const Color _ink = Color(0xFF2A1A0E);

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final left = (target.center.dx - _width / 2)
        .clamp(12.0, screen.width - _width - 12.0)
        .toDouble();
    final below = target.center.dy < screen.height / 2;
    final tailX = (target.center.dx - left).clamp(14.0, _width - 14.0).toDouble();
    final last = index == count - 1;

    final bubble = Container(
      width: _width,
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
            step.title,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            step.body,
            style: GoogleFonts.poppins(fontSize: 12, height: 1.35, color: _ink),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              GestureDetector(
                key: menuTourSkipKey,
                behavior: HitTestBehavior.opaque,
                onTap: onSkip,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(
                    T('Laktawan'),
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${index + 1}/$count',
                style: GoogleFonts.poppins(fontSize: 10, color: _ink),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                key: menuTourNextKey,
                behavior: HitTestBehavior.opaque,
                onTap: onNext,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.primaryDark, width: 2),
                  ),
                  child: Text(
                    last ? T('Tapos na') : T('Sunod'),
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

    final tail = Padding(
      padding: EdgeInsets.only(left: tailX - 8),
      child: CustomPaint(
        size: const Size(16, 9),
        painter: _TailPainter(up: !below),
      ),
    );

    return Positioned(
      left: left,
      top: below ? target.bottom + _gap : null,
      bottom: below ? null : screen.height - target.top + _gap,
      width: _width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: below ? [tail, bubble] : [bubble, tail],
      ),
    );
  }
}

/// A small pointer: flat edge against the bubble, apex toward the control.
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
    canvas.drawPath(path, Paint()..color = _MenuTourBubble._bubble);
    final edge = Paint()
      ..color = AppColors.primaryDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(path, edge);
  }

  @override
  bool shouldRepaint(covariant _TailPainter oldDelegate) => oldDelegate.up != up;
}
