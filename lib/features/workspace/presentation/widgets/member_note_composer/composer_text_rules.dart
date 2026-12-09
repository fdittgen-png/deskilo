// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the composer's text rules, apart from its state. No widget.

/// The text with [token] inserted over the selection ([start]..[end]; null: at the end), padded with spaces so a
/// link never glues to a word; [caret] lands after the token and its space.
({String text, int caret}) textWithToken(String text, {required int? start, required int? end, required String token}) {
  final at = start ?? text.length;
  final before = text.substring(0, at);
  final after = text.substring(end ?? at);
  final glued = StringBuffer(before);
  if (before.isNotEmpty && !before.endsWith(' ')) glued.write(' ');
  glued.write(token);
  if (!after.startsWith(' ')) glued.write(' ');
  final caret = glued.length;
  glued.write(after);
  return (text: glued.toString(), caret: caret);
}

/// #821 — the counter stays silent until [left] characters remain within [from].
bool counterShown({required bool compact, required int left, required int from}) => compact && left <= from;
