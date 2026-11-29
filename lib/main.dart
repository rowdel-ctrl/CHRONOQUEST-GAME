import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/splash/splash_screen.dart';
import 'services/audio_service.dart';
import 'services/storage_service.dart';
import 'services/api_service.dart';
import 'services/question_sync.dart';
import 'data/question_bank.dart';
import 'app.dart';
import 'core/app_language.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to landscape for game experience
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Hide status bar for immersive game
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // The splash is drawn at once; everything below loads behind it and moves its
  // line along. The app shows when it is all done (and the splash has had its
  // moment).
  runApp(
    BootApp(
      load: _load,
      app: () => const ProviderScope(child: ChronoQuestApp()),
    ),
  );
}

/// Opens the saved data, the questions and the audio, reporting how far it has got.
Future<void> _load(BootProgress progress) async {
  // Initialize Hive for local storage
  await StorageService.initHive();
  progress.value.value = 0.3;
  progress.hero.value = StorageService.getCharacter();
  AudioService().loadSaved();
  // The language the student chose on the first launch (Tagalog until then).
  AppLanguage.current =
      StorageService.getLanguage() == 'en' ? AppLang.en : AppLang.tl;

  // Load quiz questions from assets/data/*.json before any screen can ask
  // QuestionBank for questions. This replaced a ~5,300-line hardcoded Dart
  // literal, so it's no longer instant/synchronous — it must complete
  // before the first level starts.
  await QuestionBank.loadAll();
  progress.value.value = 0.8;

  // Questions the student's teacher published, saved from the last time the
  // phone was online. Used straight away, so they work offline.
  final student = StorageService.getStudent();
  if (student != null) QuestionSync.restore(student.classCode);

  // Retry any quiz results that failed to submit while offline last session.
  // Fire-and-forget: don't block app launch on network access, and any
  // still-unsent results just stay queued for the next attempt.
  ApiService().flushPendingResults();
  progress.value.value = 0.95;
}
