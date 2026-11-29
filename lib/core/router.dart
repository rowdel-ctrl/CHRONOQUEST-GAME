// Destination in your repo: lib/core/router.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/menu_tour.dart';
import '../services/guest_mode.dart';
import '../services/storage_service.dart';
import 'constants.dart';
import '../providers/game_provider.dart' show PowerUpKind;
import '../screens/auth/language_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/change_password_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/move_up_screen.dart';
import '../screens/auth/username_screen.dart';
import '../screens/auth/welcome_screen.dart';
import '../screens/home/character_selection_screen.dart';
import '../screens/home/era_selection_screen.dart';
import '../screens/settings/controls_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/sound_screen.dart';
import '../screens/game/background_history_screen.dart';
import '../screens/game/full_story_screen.dart';
import '../screens/game/lesson_card_screen.dart';
import '../screens/game/restart_level_screen.dart';
import '../screens/game/level_select_screen.dart';
import '../screens/game/game_screen.dart';
import '../screens/game/level_complete_screen.dart';
import '../screens/game/level_failed_screen.dart';
import '../screens/game/era_complete_screen.dart';
import '../screens/profile/badges_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/shop/shop_screen.dart';
import '../screens/profile/leaderboard_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

/// Whether the student has picked a language. A storage that cannot be read (a test) counts as
/// chosen, so nothing is sent to the language screen by mistake.
bool _languageChosen() {
  try {
    return StorageService.hasLanguageChoice();
  } catch (_) {
    return true;
  }
}

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: DevFlags.skipAuth ? DevFlags.startRoute : '/login',
  redirect: (context, state) async {
    if (DevFlags.skipAuth) return null;

    // The first launch asks for the language before anything else. Once chosen, the
    // language screen is not shown again (Settings changes it).
    if (!_languageChosen()) {
      return state.matchedLocation == '/language' ? null : '/language';
    }

    // A guest has no token but is signed in for as long as the game stays open.
    final isGuest = GuestMode.active;
    final hasToken = await StorageService.hasToken() || isGuest;
    final isLoginRoute = state.matchedLocation == '/login';
    final isForgotRoute = state.matchedLocation == '/forgot-password';
    final isMoveUpRoute = state.matchedLocation == '/move-up';
    final isChangePwRoute = state.matchedLocation == '/change-password';

    // Forgetting a password happens before signing in, so it is open to everyone
    // who is signed out.
    // Moving to a new class happens before signing in too: the old class has ended.
    if (!hasToken && !isLoginRoute && !isForgotRoute && !isMoveUpRoute) {
      return '/login';
    }
    if (hasToken && (isLoginRoute || isForgotRoute || isMoveUpRoute)) {
      return '/character-selection';
    }
    if (hasToken && !isGuest && !isChangePwRoute) {
      final student = StorageService.getStudent();
      if (student?.mustChangePassword == true) return '/change-password';
    }
    return null;
  },
  routes: [
    GoRoute(
      path: '/language',
      builder: (context, state) => const LanguageScreen(),
    ),
    GoRoute(
      path: '/login',
      // A message can come with it ("I don't have a code" on the move-up screen).
      builder: (context, state) =>
          LoginScreen(notice: state.extra is String ? state.extra as String : null),
    ),
    GoRoute(
      path: '/move-up',
      // Opened from the sign-in screen when the class has ended. Reached any other way
      // (a deep link, a restart) there is nothing to move, so back to sign in.
      redirect: (context, state) => state.extra is MoveUpArgs ? null : '/login',
      builder: (context, state) =>
          MoveUpScreen(args: state.extra! as MoveUpArgs),
    ),
    GoRoute(
      path: '/forgot-password',
      // Opened from the sign-in screen with what was typed there. Reached any other
      // way (a deep link, a restart) there is nothing to show, so back to sign in.
      redirect: (context, state) =>
          state.extra is ForgotPasswordArgs ? null : '/login',
      builder: (context, state) {
        final args = state.extra! as ForgotPasswordArgs;
        return ForgotPasswordScreen(
          classCode: args.classCode,
          username: args.username,
        );
      },
    ),
    GoRoute(
      path: '/change-password',
      builder: (context, state) => const ChangePasswordScreen(),
    ),
    GoRoute(
      path: '/welcome',
      builder: (context, state) => const WelcomeScreen(),
    ),
    GoRoute(
      path: '/your-username',
      builder: (context, state) => const UsernameScreen(),
    ),
    GoRoute(
      path: '/character-selection',
      builder: (context, state) => const MenuTourHost(
        screen: 'character-selection',
        targets: {
          'choose': CharacterSelectionScreen.chooseKey,
          'shop': CharacterSelectionScreen.shopKey,
          'hearts': heroHeartsKey,
          'practice': heroPracticeKey,
          'trophy': heroTrophyKey,
          'help': heroHelpKey,
          'profile': heroProfileKey,
          'settings': heroSettingsKey,
        },
        child: CharacterSelectionScreen(),
      ),
    ),
    GoRoute(
      path: '/era-selection',
      builder: (context, state) => const MenuTourHost(
        screen: 'era-selection',
        targets: {'stage': eraStageKey},
        child: EraSelectionScreen(),
      ),
    ),
    // The practice room: the first level of the first era, played with nothing saved.
    GoRoute(
      path: '/practice',
      builder: (context, state) => const GameScreen(
        eraId: 'pre-colonial',
        level: 1,
        practice: true,
      ),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const MenuTourHost(
        screen: 'settings',
        targets: {
          'sound': SettingsScreen.soundKey,
          'controls': SettingsScreen.controlsKey,
          'language': SettingsScreen.languageKey,
        },
        child: SettingsScreen(),
      ),
    ),
    GoRoute(
      path: '/settings/controls',
      builder: (context, state) => const ControlsScreen(),
    ),
    GoRoute(
      path: '/settings/sound',
      builder: (context, state) => const SoundScreen(),
    ),
    GoRoute(
      path: '/background/:eraId',
      builder: (context, state) => BackgroundHistoryScreen(
        eraId: state.pathParameters['eraId']!,
      ),
    ),
    GoRoute(
      path: '/story/:eraId/:chapter',
      builder: (context, state) => FullStoryScreen(
        eraId: state.pathParameters['eraId']!,
        chapter: int.tryParse(state.pathParameters['chapter'] ?? '') ?? 0,
      ),
    ),
    GoRoute(
      path: '/level-select/:eraId',
      builder: (context, state) {
        final eraId = state.pathParameters['eraId']!;
        return MenuTourHost(
          screen: 'level-select',
          targets: {
            'level1': LevelSelectScreen.nodeKey(1),
            // The boss is the last level of the era.
            'boss': LevelSelectScreen.nodeKey(getEraById(eraId).levels.length),
          },
          child: LevelSelectScreen(eraId: eraId),
        );
      },
    ),
    GoRoute(
      path: '/lesson/:eraId/:level',
      builder: (context, state) => LessonCardScreen(
        eraId: state.pathParameters['eraId']!,
        level: int.parse(state.pathParameters['level']!),
      ),
    ),
    GoRoute(
      path: '/game/:eraId/:level',
      builder: (context, state) => GameScreen(
        eraId: state.pathParameters['eraId']!,
        level: int.parse(state.pathParameters['level']!),
      ),
    ),
    GoRoute(
      path: '/restart/:eraId/:level',
      builder: (context, state) => RestartLevelScreen(
        eraId: state.pathParameters['eraId']!,
        level: int.parse(state.pathParameters['level']!),
      ),
    ),
    GoRoute(
      path: '/level-complete/:eraId/:level',
      builder: (context, state) => MenuTourHost(
        screen: 'level-complete',
        targets: const {
          'artifacts': LevelCompleteScreen.artifactsKey,
          'coins': LevelCompleteScreen.coinsKey,
        },
        child: LevelCompleteScreen(
          eraId: state.pathParameters['eraId']!,
          level: int.parse(state.pathParameters['level']!),
          // GameScreen passes the finished attempt's real result here. Anything
          // else reaching this route (deep link, hot restart) has no result to
          // show, so it falls back to zeroes rather than invented numbers.
          result: state.extra is LevelCompleteResult
              ? state.extra! as LevelCompleteResult
              : LevelCompleteResult.empty,
        ),
      ),
    ),
    GoRoute(
      path: '/level-failed/:eraId/:level',
      builder: (context, state) => LevelFailedScreen(
        eraId: state.pathParameters['eraId']!,
        level: int.parse(state.pathParameters['level']!),
      ),
    ),
    GoRoute(
      path: '/era-complete/:eraId',
      builder: (context, state) => EraCompleteScreen(
        eraId: state.pathParameters['eraId']!,
        // The boss fight's coins, when GameScreen sends the result along.
        coins: state.extra is LevelCompleteResult
            ? (state.extra! as LevelCompleteResult).coins
            : 0,
        // And the badges it earned.
        badges: state.extra is LevelCompleteResult
            ? (state.extra! as LevelCompleteResult).badges
            : const [],
        // And the power-ups it gave.
        powerUps: state.extra is LevelCompleteResult
            ? (state.extra! as LevelCompleteResult).powerUps
            : const [],
      ),
    ),
    GoRoute(
      path: '/leaderboard',
      builder: (context, state) => const LeaderboardScreen(),
    ),
    GoRoute(
      path: '/shop',
      builder: (context, state) => MenuTourHost(
        screen: 'shop',
        targets: {
          'coins': ShopScreen.coinsKey,
          'heart': ShopScreen.buyHeartKey,
          'power': ShopScreen.buyKey(PowerUpKind.fiftyFifty),
        },
        child: const ShopScreen(),
      ),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => MenuTourHost(
        screen: 'profile',
        targets: {
          'era': ProfileScreen.eraKey(allEras.first.id),
          'badges': ProfileScreen.badgesKey,
          'codex': ProfileScreen.codexKey,
        },
        child: const ProfileScreen(),
      ),
    ),
    GoRoute(
      path: '/badges',
      builder: (context, state) => const BadgesScreen(),
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: Text(
        'Page not found: ${state.error}',
        style: const TextStyle(fontSize: 16),
      ),
    ),
  ),
);
