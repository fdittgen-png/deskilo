// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new switch does when it is off, as the command line says it: "shown:…", "keeps:…" or "refuses:fn1,fn2:…".
import 'plan.dart';

/// The part of the table a surface belongs to; a surface that is not named here is the business's own.
String whenOffPart(String surface) => switch (surface) {
      'reserve' || 'calendar' || 'kiosk' => 'places',
      'members' || 'messages' => 'people',
      'money' => 'billing',
      _ => 'space',
    };

/// The answer to --when-off, read and held against its form.
class WhenOffRequest {
  const WhenOffRequest._(this.kind, this.functions, this.what);

  /// Reads [value]; refuses an unknown kind, a refusal without a function of the server, and a text too short to say
  /// what goes. Whether the functions really refuse is the lint's to see: their gate is written after this command.
  factory WhenOffRequest.parse(String value) {
    final [kind, ...rest] = value.split(':');
    if (!_types.containsKey(kind)) {
      throw NewFeatureRefusal('--when-off "$value": expected "shown:…", "keeps:…" or "refuses:function,function:…"');
    }
    final functions = kind == 'refuses' && rest.isNotEmpty
        ? [for (final f in rest.removeAt(0).split(',')) f.trim()]
        : const <String>[];
    if (kind == 'refuses' && !functions.every(RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch) || kind == 'refuses' && functions.isEmpty) {
      throw NewFeatureRefusal('--when-off "$value": name the functions of the server that refuse, then what goes');
    }
    final what = rest.join(':').trim();
    if (what.split(RegExp(r'\s+')).length < 3 || what.contains('\n')) {
      throw NewFeatureRefusal('--when-off "$value": say in one line, in three words or more, what goes or what stays');
    }
    return WhenOffRequest._(kind, functions, what);
  }

  static const _types = {'shown': 'ShownNoMore', 'keeps': 'KeepsApplying', 'refuses': 'Refuses'};

  /// shown, keeps or refuses.
  final String kind;

  /// The functions of the server that refuse, for a kind that refuses.
  final List<String> functions;

  /// What goes or what stays, for a developer.
  final String what;

  /// Whether an owner needs a sentence written for this switch, which the command leaves to a person.
  bool get needsSentence => kind == 'keeps';

  /// The line of the table for the switch [reference], each argument on its own line.
  String line(String reference) => [
        '  $reference: ${_types[kind]}(',
        if (functions.isNotEmpty) '    [${functions.map((f) => "'$f'").join(', ')}],',
        '    ${_quoted(what)},',
        '  ),',
      ].join('\n');
}

/// [text] as a Dart string, in double quotes when it holds an apostrophe.
String _quoted(String text) {
  final safe = text.replaceAll(r'\', r'\\').replaceAll(r'$', r'\$');
  if (!safe.contains("'")) return "'$safe'";
  return '"${safe.replaceAll('"', r'\"')}"';
}
