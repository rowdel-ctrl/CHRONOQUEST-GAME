import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronoquest/widgets/menu_tour.dart';
import 'package:chronoquest/widgets/tour_bubble.dart';

const _choose = Key('tour_choose');
const _shop = Key('tour_shop');

/// The saved tour steps (one bit per step), kept in memory for the test.
class _Store {
  int done;
  _Store(this.done);
}

/// A stand-in menu screen: two controls the tour can point at.
Widget _host(String screen, _Store store, {GlobalKey<NavigatorState>? navigatorKey}) =>
    MaterialApp(
      navigatorKey: navigatorKey,
      home: MenuTourHost(
        screen: screen,
        targets: const {'choose': _choose, 'shop': _shop},
        readDone: () => store.done,
        saveDone: (m) async => store.done = m,
        child: const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(key: _choose, width: 120, height: 48),
                SizedBox(height: 300),
                SizedBox(key: _shop, width: 120, height: 48),
              ],
            ),
          ),
        ),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
  }
}

void main() {
  final all = (1 << menuTourSteps().length) - 1;

  testWidgets('the first step shows on its screen, with a ring on its control', (tester) async {
    await tester.pumpWidget(_host('character-selection', _Store(0)));
    await _settle(tester);

    expect(find.text('Pumili ng bayani'), findsOneWidget);
    expect(find.byKey(menuTourNextKey), findsOneWidget);
    final ring = tester.getRect(find.byKey(TourBubble.ringKey));
    expect(ring.contains(tester.getCenter(find.byKey(_choose))), isTrue);
  });

  testWidgets('a screen with no steps shows nothing', (tester) async {
    await tester.pumpWidget(_host('a-screen-without-steps', _Store(0)));
    await _settle(tester);

    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  testWidgets('Next marks the step done and shows the next one on the same screen',
      (tester) async {
    final store = _Store(0);
    await tester.pumpWidget(_host('character-selection', store));
    await _settle(tester);

    await tester.tap(find.byKey(menuTourNextKey));
    await _settle(tester);

    expect(store.done, 1);
    expect(find.text('Pumili ng bayani'), findsNothing);
    expect(find.text('Ang tindahan'), findsOneWidget);
  });

  testWidgets('tapping the highlighted control itself also finishes the step',
      (tester) async {
    final store = _Store(0);
    await tester.pumpWidget(_host('character-selection', store));
    await _settle(tester);

    await tester.tapAt(tester.getCenter(find.byKey(_choose)));
    await _settle(tester);

    expect(store.done, 1);
    expect(find.text('Ang tindahan'), findsOneWidget);
  });

  testWidgets('steps done on another visit are not shown again, in any order',
      (tester) async {
    // The first step (the hero button) is already done: this screen goes straight to the shop.
    await tester.pumpWidget(_host('character-selection', _Store(1)));
    await _settle(tester);

    expect(find.text('Pumili ng bayani'), findsNothing);
    expect(find.text('Ang tindahan'), findsOneWidget);
  });

  testWidgets('Skip ends the whole tour at once', (tester) async {
    final store = _Store(0);
    await tester.pumpWidget(_host('character-selection', store));
    await _settle(tester);

    await tester.tap(find.byKey(menuTourSkipKey));
    await _settle(tester);

    expect(store.done, all);
    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  testWidgets(
      'the bubble goes away while another screen is opened over its screen, and comes back after',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_host('character-selection', _Store(0), navigatorKey: navigator));
    await _settle(tester);
    expect(find.byKey(menuTourNextKey), findsOneWidget);

    // e.g. the student taps the Profile button: the hero screen stays alive underneath.
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('on top')),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('on top'), findsOneWidget);
    expect(find.byKey(menuTourNextKey), findsNothing, reason: 'no bubble over another screen');

    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(find.byKey(menuTourNextKey), findsOneWidget, reason: 'back on its own screen');
  });

  testWidgets('a finished tour shows nothing', (tester) async {
    await tester.pumpWidget(_host('character-selection', _Store(all)));
    await _settle(tester);

    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  test('the first four steps never move (phones that did them keep them done)', () {
    final steps = menuTourSteps();
    expect(steps.take(4).map((s) => '${s.screen}/${s.target}').toList(), [
      'character-selection/choose',
      'character-selection/shop',
      'era-selection/stage',
      'level-select/level1',
    ]);
  });

  test('the tour covers every menu screen, with no step listed twice', () {
    final steps = menuTourSteps();
    expect(steps.map((s) => s.screen).toSet(), {
      'character-selection',
      'era-selection',
      'level-select',
      'shop',
      'profile',
      'settings',
      'level-complete',
    });
    final ids = steps.map((s) => '${s.screen}/${s.target}').toList();
    expect(ids.toSet().length, ids.length);
    // One bit per step in a saved number: the list must stay short enough for it.
    expect(steps.length, lessThan(50));
  });

  test('every step has its own title and text', () {
    for (final s in menuTourSteps()) {
      expect(s.title.trim(), isNotEmpty, reason: '${s.screen}/${s.target}');
      expect(s.body.trim(), isNotEmpty, reason: '${s.screen}/${s.target}');
    }
  });
}
