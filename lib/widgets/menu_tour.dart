import 'dart:async';

import 'package:flutter/material.dart';
import '../core/app_language.dart';
import '../services/storage_service.dart';
import 'tour_bubble.dart';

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
/// student is there, whatever order the screens are visited in. A step is done when the
/// student taps Next or taps the highlighted control itself; Skip ends the whole tour.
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
      // ── Added later: new steps only go at the END, so a phone that already did the
      // steps above keeps them done (each step is one bit, by its place in this list).
      MenuTourStep(
        screen: 'character-selection',
        target: 'hearts',
        title: T('Ang puso mo'),
        body: T('Nawawalan ka ng puso kapag natamaan ka. Bumabalik ito paglipas ng oras, o bumili sa tindahan.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'practice',
        title: T('Pagsasanay'),
        body: T('Subukan ang mga kontrol dito. Walang nase-save.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'trophy',
        title: T('Ang ranggo'),
        body: T('Tingnan kung nasaan ka sa klase at sa paaralan.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'help',
        title: T('Tulong'),
        body: T('Pindutin ito para ulitin ang gabay na ito, kahit kailan.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'profile',
        title: T('Ang profile mo'),
        body: T('Makikita dito ang bayani, progreso, at mga badge mo.'),
      ),
      MenuTourStep(
        screen: 'character-selection',
        target: 'settings',
        title: T('Mga setting'),
        body: T('Tunog, kontrol, at wika ay dito.'),
      ),
      MenuTourStep(
        screen: 'level-select',
        target: 'boss',
        title: T('Ang boss level'),
        body: T('Ang huling level ng bawat panahon. Talunin ito para mabuksan ang susunod na aklat.'),
      ),
      MenuTourStep(
        screen: 'shop',
        target: 'coins',
        title: T('Ang barya mo'),
        body: T('Kumikita ka ng barya sa bawat level.'),
      ),
      MenuTourStep(
        screen: 'shop',
        target: 'heart',
        title: T('Bumili ng puso'),
        body: T('Kapag paubos na ang puso, bumili dito.'),
      ),
      MenuTourStep(
        screen: 'shop',
        target: 'power',
        title: T('Mga power-up'),
        body: T('Tumutulong sila sa mga tanong: 50/50, Time Freeze, at Shield.'),
      ),
      MenuTourStep(
        screen: 'profile',
        target: 'era',
        title: T('Ang progreso mo'),
        body: T('Isang bar para sa bawat panahon.'),
      ),
      MenuTourStep(
        screen: 'profile',
        target: 'badges',
        title: T('Mga badge'),
        body: T('Nakukuha mo ito sa magaling na paglalaro.'),
      ),
      MenuTourStep(
        screen: 'profile',
        target: 'codex',
        title: T('Ang Kodeks'),
        body: T('Dito ang mga kaalamang nakolekta mo.'),
      ),
      MenuTourStep(
        screen: 'settings',
        target: 'sound',
        title: T('Tunog'),
        body: T('Ayusin ang musika at mga tunog.'),
      ),
      MenuTourStep(
        screen: 'settings',
        target: 'controls',
        title: T('Kontrol'),
        body: T('Pumili ng joystick o mga arrow button.'),
      ),
      MenuTourStep(
        screen: 'settings',
        target: 'language',
        title: T('Wika'),
        body: T('Pumili ng Tagalog o English.'),
      ),
      MenuTourStep(
        screen: 'level-complete',
        target: 'artifacts',
        title: T('Mga artifact na napanalunan'),
        body: T('Ito ang mga artifact na nasagot mo nang tama.'),
      ),
      MenuTourStep(
        screen: 'level-complete',
        target: 'coins',
        title: T('Ang barya mo'),
        body: T('Ito ang kinita mo sa level na ito.'),
      ),
    ];

/// Keys of the menu tour buttons, for the tests.
const Key menuTourNextKey = Key('menu_tour_next');
const Key menuTourSkipKey = Key('menu_tour_skip');

/// Wraps one menu screen. When the tour has a step left for this screen, it shows that
/// step's speech bubble over the control it names. [targets] maps each step's target
/// name to the Key of the control on this screen.
class MenuTourHost extends StatefulWidget {
  final String screen;
  final Map<String, Key> targets;
  final Widget child;

  /// Where the done steps are kept (one bit per step). Defaults to the phone's storage;
  /// tests pass their own.
  final int Function()? readDone;
  final Future<void> Function(int mask)? saveDone;

  const MenuTourHost({
    super.key,
    required this.screen,
    required this.targets,
    required this.child,
    this.readDone,
    this.saveDone,
  });

  /// HELP: forgets everything the tour has shown (the menu bubbles and every in-level tip), and
  /// starts the menu tour again on the screen the button is on. [context] is the button's.
  static Future<void> replay(BuildContext context) async {
    await StorageService.resetTour();
    if (!context.mounted) return;
    context.findAncestorStateOfType<_MenuTourHostState>()?._restart();
  }

  @override
  State<MenuTourHost> createState() => _MenuTourHostState();
}

class _MenuTourHostState extends State<MenuTourHost> {
  OverlayEntry? _entry;
  Rect? _lastRect;
  Timer? _follow;
  int _tries = 0;

  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // When another screen is opened over this one, this screen stays alive underneath: its
    // bubble must go away, and come back when the screen is uncovered.
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.secondaryAnimation?.removeStatusListener(_coverChanged);
      _route = route;
      route?.secondaryAnimation?.addStatusListener(_coverChanged);
    }
  }

  void _coverChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      // Uncovered again (the screen on top was closed).
      _tries = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
    } else {
      // Another screen is coming up (or is up): take the bubble away.
      _close();
    }
  }

  @override
  void dispose() {
    _route?.secondaryAnimation?.removeStatusListener(_coverChanged);
    _follow?.cancel();
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  /// The tour was reset (HELP): drop the bubble on screen and show the first step again.
  void _restart() {
    _close();
    _tries = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  int _readDone() => widget.readDone?.call() ?? StorageService.getMenuTourDone();

  Future<void> _saveDone(int mask) =>
      widget.saveDone?.call(mask) ?? StorageService.setMenuTourDone(mask);

  /// Shows the first step left for this screen. A control that is not laid out yet is
  /// looked for again a few times (the screen may still be loading).
  void _offer() {
    if (!mounted || _entry != null) return;
    // Only on the screen the student is looking at, not on one covered by another.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final steps = menuTourSteps();
    final done = _readDone();
    final index = [
      for (var i = 0; i < steps.length; i++)
        if (done & (1 << i) == 0 && steps[i].screen == widget.screen) i
    ].firstOrNull;
    if (index == null) return;
    final step = steps[index];

    final key = widget.targets[step.target];
    final box = key == null ? null : findRenderBoxByKey(context as Element, key);
    if (box == null) {
      if (_tries++ < 10) {
        Future<void>.delayed(const Duration(milliseconds: 300), _offer);
      }
      return;
    }
    _lastRect = box.localToGlobal(Offset.zero) & box.size;
    // On a screen that scrolls (profile, settings, shop) bring the control into view.
    box.showOnScreen(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    // The screen may still be sliding in: measure again until it has settled.
    _follow?.cancel();
    _follow = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || _entry == null) return;
      final fresh = findRenderBoxByKey(context as Element, key!);
      if (fresh == null) return;
      final r = fresh.localToGlobal(Offset.zero) & fresh.size;
      if (r != _lastRect) {
        _lastRect = r;
        _entry?.markNeedsBuild();
      }
    });
    _entry = OverlayEntry(
      builder: (_) => TourBubble(
        title: step.title,
        body: step.body,
        target: _lastRect,
        actionLabel: index == steps.length - 1 ? T('Tapos na') : T('Sunod'),
        onAction: () => _finish(index),
        actionKey: menuTourNextKey,
        skipLabel: T('Laktawan'),
        onSkip: _skip,
        skipKey: menuTourSkipKey,
        progress: '${index + 1}/${steps.length}',
        // Tapping the highlighted control itself also counts, and still does its job.
        onTargetTap: () => _finish(index),
      ),
    );
    Overlay.of(context).insert(_entry!);
  }

  /// Marks the step done, takes the bubble away, and shows the next step for this screen.
  void _finish(int index) {
    if (_entry == null) return;
    _close();
    _saveDone(_readDone() | (1 << index));
    WidgetsBinding.instance.addPostFrameCallback((_) => _offer());
  }

  void _skip() {
    _close();
    _saveDone((1 << menuTourSteps().length) - 1);
  }

  void _close() {
    _follow?.cancel();
    _follow = null;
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
