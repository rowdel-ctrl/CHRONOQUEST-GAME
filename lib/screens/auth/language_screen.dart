import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_language.dart';
import '../../core/constants.dart';
import '../../providers/language_provider.dart';
import '../../widgets/game_ui.dart';
import '../../widgets/living_backdrop.dart';

/// Shown once, on the first launch: the student picks Tagalog or English. Both names are
/// written in their own language, so the choice can be read whichever one is picked. The
/// choice is saved on the phone and can be changed later in Settings.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  static const tagalogKey = ValueKey('language_tl');
  static const englishKey = ValueKey('language_en');

  void _pick(BuildContext context, WidgetRef ref, AppLang lang) {
    ref.read(languageProvider.notifier).choose(lang);
    context.go('/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: GameBackdrop(
        baseColor: AppColors.background,
        child: SafeArea(
          child: Stack(
            children: [
              const Positioned.fill(child: LivingBackdrop()),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Piliin ang wika',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accent,
                          shadows: const [
                            Shadow(color: AppColors.primaryDark, offset: Offset(0, 3))
                          ],
                        ),
                      ),
                      Text(
                        'Choose your language',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.surface,
                        ),
                      ),
                      const SizedBox(height: 28),
                      GameButton(
                        key: tagalogKey,
                        label: 'TAGALOG',
                        fontSize: 15,
                        width: 240,
                        onPressed: () => _pick(context, ref, AppLang.tl),
                      ),
                      const SizedBox(height: 14),
                      GameButton(
                        key: englishKey,
                        label: 'ENGLISH',
                        fontSize: 15,
                        width: 240,
                        onPressed: () => _pick(context, ref, AppLang.en),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
