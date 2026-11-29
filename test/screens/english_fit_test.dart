// Checks that the screens that students meet first fit on small phones when the language is
// English. It looks only for layout errors (an overflowing row or column is an exception in a
// test), so it does not depend on the words: the buttons are found by their keys.
import 'package:chronoquest/core/app_language.dart';
import 'package:chronoquest/providers/auth_provider.dart';
import 'package:chronoquest/screens/auth/language_screen.dart';
import 'package:chronoquest/screens/auth/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class _NoAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _NoAuth() : super(const AuthState());

  @override
  void clearError() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sizes = [Size(732, 320), Size(640, 360), Size(400, 700)];

Future<void> _open(WidgetTester tester, Size size, Widget home) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.binding.setSurfaceSize(size);
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.binding.setSurfaceSize(null);
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => home),
    GoRoute(path: '/login', builder: (_, __) => const Scaffold(body: Text('login stand-in'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [authProvider.overrideWith((ref) => _NoAuth())],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pump();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => AppLanguage.current = AppLang.en);
  tearDown(() => AppLanguage.current = AppLang.tl);

  for (final size in _sizes) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('the language screen fits $name in English', (tester) async {
      await _open(tester, size, const LanguageScreen());
      expect(tester.takeException(), isNull);
      expect(find.byKey(LanguageScreen.englishKey), findsOneWidget);
    });

    testWidgets('the first sign-in screen fits $name in English', (tester) async {
      await _open(
        tester,
        size,
        LoginScreen(
          scannerBuilder: (context, onRaw, onFailure) =>
              const SizedBox.shrink(),
          lastSignIn: () => null,
          connection: ValueNotifier<bool?>(null),
          checkConnection: () {},
        ),
      );
      expect(tester.takeException(), isNull, reason: 'first screen');

      await tester.tap(find.byKey(LoginScreen.newKey));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'joining the class');
    });
  }
}
