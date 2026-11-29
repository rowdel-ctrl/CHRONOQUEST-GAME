import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronoquest/widgets/menu_tour.dart';

const _choose = Key('tour_choose');
const _shop = Key('tour_shop');

/// The saved tour step, kept in memory for the test.
class _Store {
  int step;
  _Store(this.step);
}

/// A stand-in menu screen: two controls the tour can point at.
Widget _host(String screen, _Store store) => MaterialApp(
      home: MenuTourHost(
        screen: screen,
        targets: const {'choose': _choose, 'shop': _shop},
        readStep: () => store.step,
        saveStep: (s) async => store.step = s,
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
  testWidgets('the first step shows on its screen, next to its control', (tester) async {
    await tester.pumpWidget(_host('character-selection', _Store(0)));
    await _settle(tester);

    expect(find.text('Pumili ng bayani'), findsOneWidget);
    expect(find.byKey(menuTourNextKey), findsOneWidget);
  });

  testWidgets('a step for another screen does not show here', (tester) async {
    await tester.pumpWidget(_host('era-selection', _Store(0)));
    await _settle(tester);

    expect(find.text('Pumili ng bayani'), findsNothing);
    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  testWidgets('Next saves the step and shows the next one on the same screen',
      (tester) async {
    final store = _Store(0);
    await tester.pumpWidget(_host('character-selection', store));
    await _settle(tester);

    await tester.tap(find.byKey(menuTourNextKey));
    await _settle(tester);

    expect(store.step, 1);
    expect(find.text('Pumili ng bayani'), findsNothing);
    expect(find.text('Ang tindahan'), findsOneWidget);
  });

  testWidgets('Skip ends the whole tour at once', (tester) async {
    final store = _Store(0);
    await tester.pumpWidget(_host('character-selection', store));
    await _settle(tester);

    await tester.tap(find.byKey(menuTourSkipKey));
    await _settle(tester);

    expect(store.step, menuTourSteps().length);
    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  testWidgets('a finished tour shows nothing', (tester) async {
    await tester.pumpWidget(_host('character-selection', _Store(menuTourSteps().length)));
    await _settle(tester);

    expect(find.byKey(menuTourNextKey), findsNothing);
  });

  test('the tour has four steps, in the order of the screens', () {
    final steps = menuTourSteps();
    expect(steps.map((s) => s.screen).toList(), [
      'character-selection',
      'character-selection',
      'era-selection',
      'level-select',
    ]);
  });
}
