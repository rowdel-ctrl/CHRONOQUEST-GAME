import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronoquest/game/overlays/tour_tip_overlay.dart';
import 'package:chronoquest/widgets/tour_bubble.dart';

Widget _app(Widget tip) => MaterialApp(home: Scaffold(body: tip));

void main() {
  testWidgets('a tip about a thing in the level has Got it, which calls back once',
      (tester) async {
    var closed = 0;
    await tester.pumpWidget(_app(TourTipWidget(
      tip: const TourTip(
        id: 'hopper',
        title: 'Tumatalon ang hopper',
        body: 'Umiwas sa singsing kapag bumagsak na ito.',
      ),
      target: const Rect.fromLTWH(300, 200, 60, 60),
      onClose: () => closed++,
    )));

    expect(find.text('Tumatalon ang hopper'), findsOneWidget);
    expect(find.text('Umiwas sa singsing kapag bumagsak na ito.'), findsOneWidget);
    expect(find.byKey(TourBubble.ringKey), findsOneWidget);
    expect(find.byKey(TourTipWidget.skipKey), findsNothing);

    await tester.tap(find.byKey(TourTipWidget.gotItKey));
    await tester.pump();
    expect(closed, 1);
  });

  testWidgets('a tip about a control has no Got it: it waits for the student to use the control',
      (tester) async {
    var closed = 0;
    await tester.pumpWidget(_app(TourTipWidget(
      tip: const TourTip(
        id: 'practice_jump',
        title: 'Tumalon',
        body: 'Pindutin ang tumalon na button para lumundag sa butas.',
        hint: 'Subukan mo na!',
        control: TourControl.jump,
      ),
      target: const Rect.fromLTWH(600, 400, 70, 70),
      onClose: () => closed++,
    )));

    expect(find.byKey(TourTipWidget.gotItKey), findsNothing);
    expect(find.text('Subukan mo na!'), findsOneWidget);
    expect(find.byKey(TourBubble.ringKey), findsOneWidget);

    // Skip is still there, in case the student would rather not.
    await tester.tap(find.byKey(TourTipWidget.skipKey));
    await tester.pump();
    expect(closed, 1);
  });

  test('only a control tip waits for the student to act', () {
    expect(const TourTip(id: 'a', title: 't', body: 'b').waitsForAction, isFalse);
    expect(
      const TourTip(id: 'a', title: 't', body: 'b', control: TourControl.attack)
          .waitsForAction,
      isTrue,
    );
  });

  testWidgets('the tip fits a small phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(TourTipWidget(
      tip: const TourTip(
        id: 'boss_rune',
        title: 'Lapitan ang rune',
        body: 'Lapitan ang rune para sumagot. Lalabas ang tanong habang may paparating na atake.',
      ),
      target: null,
      onClose: () {},
    )));

    expect(tester.takeException(), isNull);
    expect(find.byKey(TourTipWidget.gotItKey), findsOneWidget);
  });
}
