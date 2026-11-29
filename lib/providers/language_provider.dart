import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_language.dart';
import '../services/storage_service.dart';

/// The language the student chose. Changing it rebuilds the app, so every screen shows the
/// new language at once. Saved on the phone (see [StorageService.setLanguage]).
class LanguageNotifier extends StateNotifier<AppLang> {
  LanguageNotifier() : super(AppLanguage.current);

  void choose(AppLang lang) {
    AppLanguage.current = lang;
    state = lang;
    // Fire and forget: a failed save must never stop the game (a test has no storage).
    unawaited(StorageService.setLanguage(lang == AppLang.en ? 'en' : 'tl').catchError((Object _) {}));
  }
}

final languageProvider =
    StateNotifierProvider<LanguageNotifier, AppLang>((ref) => LanguageNotifier());
