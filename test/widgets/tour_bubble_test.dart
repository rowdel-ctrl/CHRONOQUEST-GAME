import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronoquest/widgets/tour_bubble.dart';

Widget _app({Rect? target, VoidCallback? onTargetTap, Widget? under}) => MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            if (under != null) under,
            TourBubble(
              title: 'Pick your hero',
              body: 'Tap CHOOSE to play as this hero.',
              target: target,
              onTargetTap: onTargetTap,
            ),
          ],
        ),
      ),
    );

void main() {
  testWidgets('a target in the lower half: the ring is on it, the bubble sits above it',
      (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const target = Rect.fromLTWH(600, 300, 80, 60);
    await tester.pumpWidget(_app(target: target));

    final ring = tester.getRect(find.byKey(TourBubble.ringKey));
    expect(ring.contains(target.center), isTrue);
    final title = tester.getRect(find.text('Pick your hero'));
    expect(title.bottom, lessThan(ring.top), reason: 'the bubble is above the ring');
  });

  testWidgets('a target in the upper half: the bubble sits below it', (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const target = Rect.fromLTWH(100, 40, 120, 40);
    await tester.pumpWidget(_app(target: target));

    final ring = tester.getRect(find.byKey(TourBubble.ringKey));
    final title = tester.getRect(find.text('Pick your hero'));
    expect(title.top, greaterThan(ring.bottom), reason: 'the bubble is below the ring');
  });

  testWidgets('the bubble stays inside the screen, even for a target at the edge',
      (tester) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(target: const Rect.fromLTWH(590, 250, 44, 44)));

    final title = tester.getRect(find.text('Pick your hero'));
    expect(title.left, greaterThanOrEqualTo(0));
    expect(title.right, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a target that fills most of the screen gets no ring', (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(target: const Rect.fromLTWH(20, 20, 760, 360)));

    expect(find.byKey(TourBubble.ringKey), findsNothing);
    expect(find.text('Pick your hero'), findsOneWidget);
  });

  testWidgets('a drag that ends on the target is not heard as a tap', (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var heard = 0;
    await tester.pumpWidget(_app(
      target: const Rect.fromLTWH(20, 20, 760, 360),
      onTargetTap: () => heard++,
    ));

    await tester.dragFrom(const Offset(100, 300), const Offset(300, 0));
    await tester.pump();
    expect(heard, 0, reason: 'a swipe is not a choice');
  });

  testWidgets('a tap on a target too big for a ring is still heard', (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var heard = 0;
    await tester.pumpWidget(_app(
      target: const Rect.fromLTWH(20, 20, 760, 360),
      onTargetTap: () => heard++,
    ));

    expect(find.byKey(TourBubble.ringKey), findsNothing);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(heard, 1);
  });

  testWidgets('no target: no ring, the bubble floats at the top', (tester) async {
    await tester.pumpWidget(_app());

    expect(find.byKey(TourBubble.ringKey), findsNothing);
    expect(tester.getRect(find.text('Pick your hero')).top, lessThan(120));
  });

  testWidgets('tapping the target is heard, and the control underneath still gets the tap',
      (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var heard = 0;
    var underneath = 0;
    const target = Rect.fromLTWH(600, 300, 80, 60);
    await tester.pumpWidget(_app(
      target: target,
      onTargetTap: () => heard++,
      under: Positioned.fromRect(
        rect: target,
        child: GestureDetector(
          onTap: () => underneath++,
          child: const ColoredBox(color: Colors.red),
        ),
      ),
    ));

    await tester.tapAt(target.center);
    await tester.pump();
    expect(heard, 1);
    expect(underneath, 1);
  });

  testWidgets('in the app overlay (no Material above) the texts have no underline',
      (tester) async {
    // Like the menu tour: the bubble sits in an overlay, with no Scaffold or Material around it.
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(800, 400)),
        child: Theme(
          data: ThemeData(),
          child: const TourBubble(title: 'Pick your hero', body: 'Tap CHOOSE.'),
        ),
      ),
    ));

    final style = DefaultTextStyle.of(tester.element(find.text('Pick your hero'))).style;
    expect(style.decoration, anyOf(isNull, TextDecoration.none));
  });

  testWidgets('a tap away from the bubble and the target reaches what is underneath',
      (tester) async {
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var underneath = 0;
    await tester.pumpWidget(_app(
      target: const Rect.fromLTWH(600, 300, 80, 60),
      under: Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => underneath++,
        ),
      ),
    ));

    await tester.tapAt(const Offset(60, 360));
    await tester.pump();
    expect(underneath, 1);
  });
}
