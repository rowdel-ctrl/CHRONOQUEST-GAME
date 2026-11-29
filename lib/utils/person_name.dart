/// The two name boxes of "Bago ako" (Pangalan and Apelyido): how a typed name is
/// tidied and what it must look like. The server checks the same rules again.
enum NameBox { first, last }

/// A letter first, then letters, accents, spaces, hyphens, apostrophes and periods
/// (Maria Clara, Dela Cruz, Jo-Ann, O'Brien, Peña).
final _allowed = RegExp(r"^\p{L}[\p{L}\p{M} .'’-]*$", unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);

const int maxNameLength = 30;

/// Extra spaces removed and a capital letter on each word: "  dela   CRUZ " is
/// "Dela Cruz", "jo-ann o'brien" is "Jo-Ann O'Brien".
String tidyName(String raw) {
  final words = raw.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.map(_capitalize).join(' ');
}

String _capitalize(String word) {
  final out = StringBuffer();
  var capital = true;
  for (final rune in word.runes) {
    final ch = String.fromCharCode(rune);
    out.write(capital ? ch.toUpperCase() : ch.toLowerCase());
    capital = ch == '-' || ch == "'" || ch == '’';
  }
  return out.toString();
}

/// What is wrong with a tidied name for [box], in words the student can act on,
/// or null when it will do.
String? nameProblem(String tidy, NameBox box) {
  if (tidy.isEmpty) {
    return box == NameBox.first
        ? 'I-type ang pangalan mo'
        : 'I-type ang apelyido mo';
  }
  if (!_allowed.hasMatch(tidy)) {
    return 'Letra lang ang puwede dito, walang numero.';
  }
  if (_letter.allMatches(tidy).length < 2) {
    return 'Dapat hindi bababa sa 2 letra.';
  }
  if (tidy.length > maxNameLength) {
    return 'Masyadong mahaba. Hanggang $maxNameLength lang.';
  }
  if (_looksTyped(tidy)) return _notARealName;
  return null;
}

const _notARealName = 'Parang hindi totoong pangalan. I-type ang tunay mong pangalan.';

/// Vowels, with the accented ones. ñ is not one.
const _vowels = 'aeiouyáàâäãéèêëíìîïóòôöõúùûü';

/// The rows of the keyboard. Four keys in a row (asdf, qwer, zxcv) in either direction is
/// mashing, not a name. Three is not enough: "ert" is in Albert and Gertrude.
const _keyRows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];

/// Words that are real without a vowel (Jr., Sr., and the surname Ng).
const _vowelless = {'jr', 'sr', 'ng'};

/// True when the letters look typed at random rather than like a name: a word with no vowel,
/// three of one letter in a row, five consonants in a row, or four keys in a row.
bool _looksTyped(String tidy) {
  final reversedRows = [for (final row in _keyRows) row.split('').reversed.join()];
  for (final word in tidy.toLowerCase().split(RegExp(r"[ .'’-]+"))) {
    if (word.isEmpty) continue;
    // A single letter is an initial ("J. Dela Cruz"), which is fine.
    if (word.length > 1 && !_vowelless.contains(word) && !_hasVowel(word)) return true;
    if (_tripled(word) || _consonantRun(word) >= 5) return true;
    for (var i = 0; i + 4 <= word.length; i++) {
      final four = word.substring(i, i + 4);
      for (var r = 0; r < _keyRows.length; r++) {
        if (_keyRows[r].contains(four) || reversedRows[r].contains(four)) return true;
      }
    }
  }
  return false;
}

bool _hasVowel(String word) => word.runes.any((r) => _vowels.contains(String.fromCharCode(r)));

bool _tripled(String word) {
  for (var i = 0; i + 3 <= word.length; i++) {
    if (word[i] == word[i + 1] && word[i] == word[i + 2]) return true;
  }
  return false;
}

/// The most consonant letters in a row. Marks (an accent on its own) do not break a run.
int _consonantRun(String word) {
  var run = 0;
  var most = 0;
  for (final ch in word.split('')) {
    if (_letter.hasMatch(ch) && !_vowels.contains(ch)) {
      run++;
      if (run > most) most = run;
    } else if (_vowels.contains(ch)) {
      run = 0;
    }
  }
  return most;
}

/// The last name cannot be the first name again ("Juan Juan").
String? sameWordProblem(String first, String last) =>
    first.toLowerCase() == last.toLowerCase()
        ? 'Iba dapat ang apelyido sa pangalan.'
        : null;

/// What the teacher will see.
String fullName(String first, String last) => '$first $last';
