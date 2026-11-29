import 'dart:math' show Random;
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../core/constants.dart';
import '../models/codex_entry.dart';
import '../models/control_scheme.dart';
import '../models/hearts_state.dart';
import '../models/student.dart';

class StorageService {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'student_token';
  static const _studentKey = 'student_data';
  static const _characterKey = 'selected_character';

  // ─── JWT TOKEN ─────────────────────────────────────────────────────────────
  // The saved login is kept encrypted with a key that lives only in this phone's
  // keystore. If the phone puts the file back without the key (a reinstall that
  // restores the old app data) every read fails with BAD_DECRYPT, and the app used
  // to stop on its first screen for good. Now an unreadable file is wiped and
  // counts as "not logged in", so the student just signs in again.
  static Future<void> _wipeUnreadable() async {
    try {
      await _storage.deleteAll();
    } catch (_) {}
  }

  static Future<void> saveToken(String token) async {
    try {
      await _storage.write(key: _tokenKey, value: token);
    } on PlatformException {
      await _wipeUnreadable();
      await _storage.write(key: _tokenKey, value: token);
    }
  }

  static Future<String?> getToken() async {
    try {
      return await _storage.read(key: _tokenKey);
    } on PlatformException {
      await _wipeUnreadable();
      return null;
    }
  }

  static Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  static Future<void> clearToken() async {
    try {
      await _storage.delete(key: _tokenKey);
    } on PlatformException {
      await _wipeUnreadable();
    }
  }

  // ─── STUDENT DATA (Hive) ──────────────────────────────────────────────────
  static Box? _appBox;

  static Future<void> initHive() async {
    await Hive.initFlutter();
    _appBox = await Hive.openBox('chronoquest');
  }

  static Box get appBox {
    _appBox ??= Hive.box('chronoquest');
    return _appBox!;
  }

  static Future<void> saveStudent(Student student) async {
    await appBox.put(_studentKey, student.toJson());
  }

  static Student? getStudent() {
    final data = appBox.get(_studentKey);
    if (data == null) return null;
    return Student.fromJson(Map<String, dynamic>.from(data as Map));
  }

  // ─── LAST SIGN-IN ─────────────────────────────────────────────────────────
  // So "Balik na ako" only has to ask for the password. Never the password.
  static const _lastClassCodeKey = 'last_class_code';
  static const _lastUsernameKey = 'last_username';

  /// The class code and username of the last successful sign-in on this phone,
  /// or null. It survives logout (see [clearAll]).
  static ({String classCode, String username})? getLastSignIn() {
    final code = appBox.get(_lastClassCodeKey) as String?;
    final user = appBox.get(_lastUsernameKey) as String?;
    if (code == null || code.isEmpty || user == null || user.isEmpty) {
      return null;
    }
    return (classCode: code, username: user);
  }

  static Future<void> saveLastSignIn(String classCode, String username) async {
    await appBox.put(_lastClassCodeKey, classCode);
    await appBox.put(_lastUsernameKey, username);
  }

  // ─── CHARACTER SELECTION ──────────────────────────────────────────────────
  static Future<void> saveCharacter(String characterId) async {
    await appBox.put(_characterKey, characterId);
  }

  static String getCharacter() {
    return appBox.get(_characterKey, defaultValue: 'boy') as String;
  }

  // ─── CONTROL SCHEME ───────────────────────────────────────────────────────
  static const _controlSchemeKey = 'control_scheme';

  /// Movement controls chosen in Settings. Joystick until a student picks
  /// otherwise.
  static ControlScheme getControlScheme() =>
      ControlScheme.fromName(appBox.get(_controlSchemeKey) as String?);

  static Future<void> setControlScheme(ControlScheme scheme) async {
    await appBox.put(_controlSchemeKey, scheme.name);
  }

  // ─── SOUND (Settings > Tunog) ─────────────────────────────────────────────
  static bool getSoundEnabled() =>
      appBox.get('sound_enabled', defaultValue: true) as bool;
  static bool getMusicEnabled() =>
      appBox.get('music_enabled', defaultValue: true) as bool;
  static double getSoundVolume() =>
      (appBox.get('sound_volume', defaultValue: 1.0) as num).toDouble();
  static double getMusicVolume() =>
      (appBox.get('music_volume', defaultValue: 1.0) as num).toDouble();

  static Future<void> setSoundEnabled(bool v) => appBox.put('sound_enabled', v);
  static Future<void> setMusicEnabled(bool v) => appBox.put('music_enabled', v);
  static Future<void> setSoundVolume(double v) => appBox.put('sound_volume', v);
  static Future<void> setMusicVolume(double v) => appBox.put('music_volume', v);

  // ─── TESTING SWITCH ───────────────────────────────────────────────────────
  static const _unlockAllKey = 'dev_unlock_all';

  /// Whether every era and level is shown as unlocked (a temporary testing
  /// aid; see `unlock_all_provider.dart`).
  static bool getUnlockAll() =>
      appBox.get(_unlockAllKey, defaultValue: false) as bool;

  static const _deviceIdKey = 'device_id';

  /// A random id for this phone, made the first time it is asked for and kept across logouts.
  /// Sent with every sign-in so the server can tell "the same phone again" from "another
  /// phone" (one active session per student).
  static Future<String> deviceId() async {
    final saved = appBox.get(_deviceIdKey) as String?;
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final made = List.generate(
        24, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await appBox.put(_deviceIdKey, made);
    return made;
  }

  static Future<void> setUnlockAll(bool value) async {
    await appBox.put(_unlockAllKey, value);
  }

  // ─── ERA PROGRESS CACHE ───────────────────────────────────────────────────
  static Future<void> cacheEraProgress(
      String eraId, Map<String, dynamic> progress) async {
    await appBox.put('era_progress_$eraId', progress);
  }

  static Map<String, dynamic>? getCachedEraProgress(String eraId) {
    final data = appBox.get('era_progress_$eraId');
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }

  // ─── LEVEL PROGRESS ──────────────────────────────────────────────────────
  static Future<void> saveLevelCompleted(
      String eraId, int level, int stars) async {
    final key = 'levels_$eraId';
    final Map<dynamic, dynamic> levels =
        Map<dynamic, dynamic>.from(appBox.get(key, defaultValue: {}) as Map);
    levels[level.toString()] = stars;
    await appBox.put(key, levels);
  }

  static Map<int, int> getCompletedLevels(String eraId) {
    final key = 'levels_$eraId';
    final data = appBox.get(key);
    if (data == null) return {};
    final Map<dynamic, dynamic> raw = Map<dynamic, dynamic>.from(data as Map);
    return raw.map((k, v) => MapEntry(int.parse(k.toString()), v as int));
  }

  // ─── THE BOOK WAITING TO BE UNCHAINED ─────────────────────────────────────
  // Set when a boss is beaten for the first time and the next era opens, cleared when the era
  // shelf has played the chain break. It is kept on the phone so the break still plays if the
  // app is closed after the boss fell, and plays only once.
  static const _pendingBookKey = 'pending_book_unlock';

  /// What was last set, kept in memory too: the box writes to the file first and shows the new
  /// value only afterwards, and the shelf must not see a mark it has just cleared.
  static String? _pendingBookMemory;
  static bool _pendingBookKnown = false;

  static String? getPendingBookUnlock() => _pendingBookKnown ? _pendingBookMemory : appBox.get(_pendingBookKey) as String?;

  static Future<void> setPendingBookUnlock(String? eraId) async {
    _pendingBookMemory = eraId;
    _pendingBookKnown = true;
    try {
      await (eraId == null ? appBox.delete(_pendingBookKey) : appBox.put(_pendingBookKey, eraId));
    } catch (_) {
      // The mark is a nicety: with no storage the book simply comes open without the show.
    }
  }

  /// Forgets what was set in memory, so the box is read again. For a test that clears the box.
  @visibleForTesting
  static void resetPendingBookForTesting() => _forgetPendingBook();

  static void _forgetPendingBook() {
    _pendingBookMemory = null;
    _pendingBookKnown = false;
  }

  // ─── PENDING RESULTS (offline queue) ──────────────────────────────────────
  static const _pendingResultsKey = 'pending_results';

  static Future<void> queuePendingResult(
      Map<String, dynamic> resultJson) async {
    final List<dynamic> pending = List<dynamic>.from(
        appBox.get(_pendingResultsKey, defaultValue: []) as List);
    pending.add(resultJson);
    await appBox.put(_pendingResultsKey, pending);
  }

  static List<Map<String, dynamic>> getPendingResults() {
    final List<dynamic> pending = List<dynamic>.from(
        appBox.get(_pendingResultsKey, defaultValue: []) as List);
    return pending.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> clearPendingResults() async {
    await appBox.put(_pendingResultsKey, []);
  }

  // ─── CODEX (claimed artifacts) ───────────────────────────────────────────
  // One key per era, matching the 'levels_<eraId>' pattern above. Stored as
  // a map keyed by questionId rather than a list, so re-claiming the same
  // artifact on a replay updates in place instead of duplicating the tile.

  static String _codexKey(String eraId) => 'codex_$eraId';

  /// Records a claimed artifact. Idempotent per question: claiming the same
  /// one again (replaying a level) overwrites rather than appends.
  static Future<void> saveCodexEntry(CodexEntry entry) async {
    final key = _codexKey(entry.eraId);
    final Map<dynamic, dynamic> entries =
        Map<dynamic, dynamic>.from(appBox.get(key, defaultValue: {}) as Map);
    entries[entry.questionId] = entry.toJson();
    await appBox.put(key, entries);
  }

  /// Every artifact claimed in [eraId], newest claim first.
  static List<CodexEntry> getCodexEntries(String eraId) {
    final data = appBox.get(_codexKey(eraId));
    if (data == null) return [];
    final Map<dynamic, dynamic> raw = Map<dynamic, dynamic>.from(data as Map);
    final entries = raw.values
        .map((e) => CodexEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    entries.sort((a, b) => b.claimedAtMs.compareTo(a.claimedAtMs));
    return entries;
  }

  /// Total claimed across every era — the Profile tab's headline count.
  static int getCodexTotal() {
    return allEras.fold(0, (sum, era) => sum + getCodexEntries(era.id).length);
  }

  // ─── LANGUAGE ─────────────────────────────────────────────────────────────
  // "tl" or "en". Kept per phone across logout, like the sound. Missing until the student
  // chooses on the first launch.
  static const _languageKey = 'app_language';

  static bool hasLanguageChoice() => appBox.get(_languageKey) is String;

  /// The saved code: "en" for English, anything else (or nothing saved) is Tagalog.
  static String getLanguage() {
    final v = appBox.get(_languageKey);
    return v is String ? v : 'tl';
  }

  static Future<void> setLanguage(String code) async {
    await appBox.put(_languageKey, code);
  }

  // ─── IN-LEVEL TIPS (speech bubbles: boss rune, hoppers, the HUD, the first question) ──
  static const _tipPrefix = 'tip_seen_';
  static String _tipKey(String id) => '$_tipPrefix$id';

  /// Whether the tip [id] was already shown on this phone. False if storage is unavailable.
  static bool hasSeenTip(String id) {
    try {
      return appBox.get(_tipKey(id), defaultValue: false) as bool;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markTipSeen(String id) async {
    await appBox.put(_tipKey(id), true);
  }

  // ─── MENU TOUR (speech bubbles on the hero, era and level screens) ─────────
  static const _menuTourDoneKey = 'menu_tour_done';

  // Kept in memory too: a write to the box finishes a moment later, and the next screen
  // must already see the step as done.
  static int? _menuTourDoneCache;

  /// Which menu tour steps are done, one bit per step (bit 0 = the first step).
  static int getMenuTourDone() {
    final cached = _menuTourDoneCache;
    if (cached != null) return cached;
    try {
      return appBox.get(_menuTourDoneKey, defaultValue: 0) as int;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setMenuTourDone(int mask) async {
    _menuTourDoneCache = mask;
    try {
      await appBox.put(_menuTourDoneKey, mask);
    } catch (_) {
      // storage unavailable: the tour simply shows again next time
    }
  }

  /// HELP on the hero screen: the whole tour (the menu bubbles and every in-level tip) will
  /// show again.
  static Future<void> resetTour() async {
    _menuTourDoneCache = 0;
    try {
      final tips = [
        for (final key in appBox.keys)
          if (key is String && key.startsWith(_tipPrefix)) key,
      ];
      await appBox.deleteAll(tips);
      await appBox.put(_menuTourDoneKey, 0);
    } catch (_) {
      // storage unavailable: nothing was saved, so there is nothing to clear
    }
  }

  /// Clears the in-memory copy (tests, and logout through [clearAll]).
  static void forgetTourCache() => _menuTourDoneCache = null;

  /// Whether the story of an era was read through on this phone (the background
  /// screen then shows LAKTAWAN and has no locks).
  static bool hasReadHistory(String eraId) =>
      appBox.get('history_read_$eraId', defaultValue: false) as bool;

  static Future<void> markHistoryRead(String eraId) async {
    await appBox.put('history_read_$eraId', true);
  }

  /// Whether a chapter of an era's full story was scrolled through to its end on this
  /// phone (the button on the story card then turns green).
  static bool hasReadChapter(String eraId, int index) =>
      appBox.get('history_full_${eraId}_$index', defaultValue: false) as bool;

  static Future<void> markChapterRead(String eraId, int index) async {
    await appBox.put('history_full_${eraId}_$index', true);
  }

  /// Whether the lesson card of a level (chapter `index`, 0-based) was finished on this phone:
  /// the reading time was up and the text was read to its end. Replaying the level then
  /// opens the start button at once.
  static bool hasDoneLesson(String eraId, int index) =>
      appBox.get('lesson_done_${eraId}_$index', defaultValue: false) as bool;

  static Future<void> markLessonDone(String eraId, int index) async {
    await appBox.put('lesson_done_${eraId}_$index', true);
  }

  // ─── HEARTS (persistent, level-attempt gate) ─────────────────────────────
  static const _heartsCountKey = 'hearts_count';
  static const _heartsRegenStartKey = 'hearts_regen_start_ms';

  static HeartsState getHeartsState() {
    final count = appBox.get(_heartsCountKey) as int?;
    if (count == null) return HeartsState.initial();
    return HeartsState(
      count: count,
      regenStartMs: appBox.get(_heartsRegenStartKey) as int?,
    );
  }

  static Future<void> saveHeartsState(HeartsState hearts) async {
    await appBox.put(_heartsCountKey, hearts.count);
    if (hearts.regenStartMs == null) {
      await appBox.delete(_heartsRegenStartKey);
    } else {
      await appBox.put(_heartsRegenStartKey, hearts.regenStartMs);
    }
  }

  // ─── HEARTS PER STUDENT ───────────────────────────────────────────────────
  // Hearts belong to the student, like the wallet: they survive logout and a
  // restart, and a student sharing the phone has their own. (They used to be one
  // set for the whole phone, which logout wiped, so logging out and restarting the
  // app gave a full set of hearts.)
  static const _heartsPerStudentPrefix = 'student_hearts_';
  static String _heartsKey(String studentId) =>
      '$_heartsPerStudentPrefix$studentId';

  static bool hasHeartsFor(String studentId) =>
      appBox.get(_heartsKey(studentId)) is Map;

  /// This student's hearts. A student with none saved yet takes what the phone
  /// kept the old way (one set per phone), or a full set if there is none.
  static HeartsState getHeartsStateFor(String studentId) {
    final raw = appBox.get(_heartsKey(studentId));
    if (raw is Map) {
      return HeartsState(
        count: (raw['count'] as num).toInt(),
        regenStartMs: (raw['regenStartMs'] as num?)?.toInt(),
      );
    }
    return getHeartsState();
  }

  static Future<void> saveHeartsStateFor(
          String studentId, HeartsState hearts) =>
      appBox.put(_heartsKey(studentId), {
        'count': hearts.count,
        'regenStartMs': hearts.regenStartMs,
      });

  /// Forgets the old one-set-per-phone hearts, once a student has taken them, so
  /// the next student on the phone starts with a full set of their own.
  static Future<void> dropPerPhoneHearts() async {
    await appBox.delete(_heartsCountKey);
    await appBox.delete(_heartsRegenStartKey);
  }

  // ─── WALLET (coins, power-ups, bought characters; one per student) ───────
  static String _walletKey(String studentId) => 'wallet_$studentId';

  /// What this student has earned and bought on this phone:
  /// {coins, fiftyFifty, timeFreeze, shield, unlocked: [characterId]}, or null.
  static Map<String, dynamic>? getWallet(String studentId) {
    final raw = appBox.get(_walletKey(studentId)) as String?;
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveWallet(
      String studentId, Map<String, dynamic> wallet) async {
    await appBox.put(_walletKey(studentId), jsonEncode(wallet));
  }

  /// Whether this phone has wallet changes the server has not taken yet. If so, at
  /// the next sign-in the phone's wallet is the newer one and goes up.
  static bool getWalletUnsynced(String studentId) =>
      appBox.get('wallet_unsynced_$studentId') == true;

  static Future<void> setWalletUnsynced(String studentId, bool value) async {
    if (value) {
      await appBox.put('wallet_unsynced_$studentId', true);
    } else {
      await appBox.delete('wallet_unsynced_$studentId');
    }
  }

  /// Empties the guest's wallet and hearts, so every guest session starts fresh.
  static Future<void> clearGuestData(String guestId) async {
    await appBox.delete(_walletKey(guestId));
    await appBox.delete('wallet_unsynced_$guestId');
    await appBox.delete(_heartsKey(guestId));
  }

  // ─── BADGES (one record per student) ──────────────────────────────────────
  static String _badgesKey(String studentId) => 'badges_$studentId';

  /// What the badges are worked out from, and which are held, for this student
  /// (see `BadgeFacts`), or null if they have none yet.
  static Map<String, dynamic>? getBadges(String studentId) {
    final raw = appBox.get(_badgesKey(studentId)) as String?;
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveBadges(
          String studentId, Map<String, dynamic> badges) =>
      appBox.put(_badgesKey(studentId), jsonEncode(badges));

  // ─── UPDATE CARD ─────────────────────────────────────────────────────────
  static const _updateDismissedKey = 'update_dismissed';

  /// The newest version the student tapped "Later" on, or null. The card does not
  /// come back for it; a newer one shows it again.
  static String? getUpdateDismissed() =>
      appBox.get(_updateDismissedKey) as String?;

  static Future<void> setUpdateDismissed(String version) =>
      appBox.put(_updateDismissedKey, version);

  // ─── DOWNLOADED QUESTIONS (teacher question bank) ────────────────────────
  static const _questionCacheKey = 'question_bank_cache';

  /// The last question download: `{classCode, tag, levels}`, or null.
  static Map<String, dynamic>? getQuestionCache() {
    final raw = appBox.get(_questionCacheKey) as String?;
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveQuestionCache(Map<String, dynamic> cache) =>
      appBox.put(_questionCacheKey, jsonEncode(cache));

  // ─── CLEAR ALL ────────────────────────────────────────────────────────────
  /// What logout does NOT wipe:
  ///  - each student's wallet (coins, power-ups, bought characters), hearts and
  ///    badges. They are saved under that student's id, so a shared phone keeps one set
  ///    per student and the next student never sees them;
  ///  - the last sign-in, so the next one only asks for the password;
  ///  - settings that belong to the phone, not the student: sound, controls, the
  ///    tour (what has been shown) and the tester's Test Mode switch.
  /// Everything else is per phone and is wiped, so the next student starts clean:
  /// the student, level progress, the codex, the queued results and the
  /// downloaded questions.
  static bool _survivesLogout(Object? key) =>
      key is String &&
      (key.startsWith('wallet_') ||
          key.startsWith('badges_') ||
          key.startsWith(_heartsPerStudentPrefix) ||
          key.startsWith(_tipPrefix) ||
          _keptAcrossLogout.contains(key));

  static const _keptAcrossLogout = {
    _lastClassCodeKey,
    _lastUsernameKey,
    _deviceIdKey,
    'sound_enabled',
    'music_enabled',
    'sound_volume',
    'music_volume',
    _controlSchemeKey,
    _menuTourDoneKey,
    _unlockAllKey,
    _updateDismissedKey,
    _languageKey,
  };

  static Future<void> clearAll() async {
    _forgetPendingBook(); // the mark is the student's own: gone with the logout
    final kept = <String, dynamic>{
      for (final key in appBox.keys)
        if (_survivesLogout(key)) key as String: appBox.get(key),
    };
    await _wipeUnreadable();
    await appBox.clear();
    await appBox.putAll(kept);
  }
}
