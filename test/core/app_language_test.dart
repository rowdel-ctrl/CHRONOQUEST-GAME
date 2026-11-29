// The menus and buttons in Tagalog or English. Questions and lessons are not in the table.
import 'package:chronoquest/core/app_language.dart';
import 'package:chronoquest/core/constants.dart';
import 'package:chronoquest/models/badge_defs.dart';
import 'package:chronoquest/providers/language_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AppLanguage.current = AppLang.tl);

  test('Tagalog is the default, and the text is shown as it is written', () {
    expect(AppLanguage.current, AppLang.tl);
    expect(T('Tama ang sagot'), 'Tama ang sagot');
    expect(T('ITULOY'), 'ITULOY');
  });

  test('English shows the English for a listed text', () {
    AppLanguage.current = AppLang.en;
    expect(T('Tama ang sagot'), 'Correct answer');
    expect(T('ITULOY'), 'CONTINUE');
    expect(T('Wika'), 'Language');
  });

  test('a text that is not in the table stays the same in English', () {
    AppLanguage.current = AppLang.en;
    expect(T('Hindi nasa listahan'), 'Hindi nasa listahan');
  });

  test('a text with values fills them in, in the chosen language', () {
    expect(TF('Artifact {number}, nakuha', {'number': 3}), 'Artifact 3, nakuha');
    AppLanguage.current = AppLang.en;
    expect(TF('Artifact {number}, nakuha', {'number': 3}), 'Artifact 3, collected');
    expect(TF('Version {from} papuntang {to}', {'from': '1.1', 'to': '1.2'}), 'Version 1.1 to 1.2');
    expect(TF('Bonus +{shown} coins', {'shown': 40}), 'Bonus +40 coins');
  });

  test('a badge is named in the language shown, even though the list was built once', () {
    final perfect = badgeFamilies.firstWhere((f) => f.id == 'perfect');
    final era = badgeFamilies.firstWhere((f) => f.id == 'era:spanish');
    final champ = badgeFamilies.firstWhere((f) => f.id == 'champ:5');
    expect(perfect.displayName, 'Perpekto!');
    AppLanguage.current = AppLang.en;
    expect(perfect.displayName, 'Perfect!');
    expect(perfect.displayRule, 'Every answer right in one level.');
    expect(era.displayName, 'Hero of ${getEraById('spanish').name}');
    expect(champ.displayName, 'Grade 5 Champion');
    expect(champ.displayRule, 'Defeat the boss of all 3 eras of Grade 5.');
    expect(badgeFamilies.firstWhere((f) => f.id == 'comeback').displayUnit, 'times');
  });

  test('choosing a language sets it at once, and choosing again switches back', () {
    final notifier = LanguageNotifier();
    expect(notifier.state, AppLang.tl);
    notifier.choose(AppLang.en);
    expect(notifier.state, AppLang.en);
    expect(AppLanguage.current, AppLang.en);
    notifier.choose(AppLang.tl);
    expect(AppLanguage.current, AppLang.tl);
  });
}
