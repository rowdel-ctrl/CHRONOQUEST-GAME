import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:chronoquest/services/storage_service.dart';

void main() {
  final dir = Directory.systemTemp.createTempSync('chronoquest_tour_reset_').path;

  setUpAll(() async {
    Hive.init(dir);
    await Hive.openBox('chronoquest');
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      Directory(dir).deleteSync(recursive: true);
    } catch (_) {}
  });

  setUp(() async {
    await StorageService.appBox.clear();
    StorageService.forgetTourCache();
  });

  test('HELP (resetTour) shows the whole tour again: the menu steps and every in-level tip',
      () async {
    await StorageService.setMenuTourDone(31);
    await StorageService.markTipSeen('hud_jump');
    await StorageService.markTipSeen('q_answers');
    await StorageService.appBox.put('sound_volume', 0.3);
    expect(StorageService.hasSeenTip('hud_jump'), isTrue);

    await StorageService.resetTour();

    expect(StorageService.getMenuTourDone(), 0);
    expect(StorageService.hasSeenTip('hud_jump'), isFalse);
    expect(StorageService.hasSeenTip('q_answers'), isFalse);
    // Read back from the box itself, not from memory.
    StorageService.forgetTourCache();
    expect(StorageService.getMenuTourDone(), 0);
    expect(StorageService.appBox.get('sound_volume'), 0.3, reason: 'nothing else is touched');
  });

  test('a step marked done is seen as done at once, before the box has finished writing',
      () async {
    final write = StorageService.setMenuTourDone(3); // not awaited, as the tour does it
    expect(StorageService.getMenuTourDone(), 3);
    await write;
  });

  test('a logout keeps what the tour has shown, so the next student on the phone is not asked twice',
      () async {
    await StorageService.setMenuTourDone(5);
    await StorageService.markTipSeen('hud_hearts');

    await StorageService.clearAll();
    StorageService.forgetTourCache();

    expect(StorageService.getMenuTourDone(), 5);
    expect(StorageService.hasSeenTip('hud_hearts'), isTrue);
  });
}
