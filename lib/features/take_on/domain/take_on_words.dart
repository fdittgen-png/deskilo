// SPDX-License-Identifier: AGPL-3.0-or-later
/// The words of the person who brings a file: what the app calls the columns and the choices in their language.
class TakeOnWords {
  /// The words for one kind of file.
  const TakeOnWords({required this.locale, this.titles = const {}, this.codes = const {}});

  /// The person's format, which decides what 1.234 is when the file itself does not.
  final String locale;

  /// The title of each column by its machine name.
  final Map<String, String> titles;

  /// The choices of the columns that hold a code (country_code, unit, capacity, courtesy): the word by the code.
  final Map<String, Map<String, String>> codes;

  /// The title of [column], or its machine name where the app has none.
  String titleOf(String column) => titles[column] ?? column;

  /// The one of [columns] that [heading] names, by its machine name or its title, or null.
  String? columnOf(String heading, List<String> columns) {
    final wanted = _folded(heading);
    return columns.where((c) => c == wanted).firstOrNull ??
        columns.where((c) => _folded(titleOf(c)) == wanted).firstOrNull;
  }

  /// What [typed] stands for in [column]: its code when it is the code or the word of exactly one choice, otherwise
  /// itself. A word two choices share is not guessed: the server names the line.
  String codeOf(String column, String typed) {
    final choices = codes[column];
    if (choices == null || choices.containsKey(typed)) return typed;
    final wanted = _folded(typed);
    final meant = [
      for (final MapEntry(key: code, value: word) in choices.entries)
        if (_folded(code) == wanted || _folded(word) == wanted) code,
    ];
    return meant.length == 1 ? meant.single : typed;
  }

  /// [text] without capitals and with one blank where it has several or a line break, as a narrow heading has.
  static String _folded(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
