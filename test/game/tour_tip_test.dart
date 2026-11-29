import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chronoquest/game/overlays/tour_tip_overlay.dart';

void main() {
  testWidgets('the tip shows its title and text, and Got it calls back once',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TourTipWidget(
          title: 'Tumatalon ang hopper',
          body: 'Umiwas sa singsing kapag bumagsak na ito.',
          onGotIt: () => taps++,
        ),
      ),
    ));

    expect(find.text('Tumatalon ang hopper'), findsOneWidget);
    expect(find.text('Umiwas sa singsing kapag bumagsak na ito.'), findsOneWidget);

    await tester.tap(find.byKey(TourTipWidget.gotItKey));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('the tip fits a small phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TourTipWidget(
          title: 'Lapitan ang rune',
          body: 'Lapitan ang rune para sumagot. Lalabas ang tanong habang may paparating na atake.',
          onGotIt: () {},
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    expect(find.byKey(TourTipWidget.gotItKey), findsOneWidget);
  });
}
