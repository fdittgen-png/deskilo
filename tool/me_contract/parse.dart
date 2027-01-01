// SPDX-License-Identifier: AGPL-3.0-or-later
//
// contracts/me/operations.txt read into one map for each operation. The file has one line for each operation, with these columns
// between "|":
//
//   id | METHOD /path | fields | what the DesKilo app's request calls | kind of data for certified apps | answer for apps
//
// A field is name:type, with "!" when it must be given. Types: uuid, datetime, date, month, bool, object, text(200), int(1..500),
// enum(a,b), and any of them as a list of at most n: uuid[50]. The word cursor says that the operation answers page by page.
// A call is function(argument=field, …): "?" after a field leaves the argument out when the field is absent, $key is the
// Idempotency-Key, an empty right side sends null. Behind it: "value name" names a plain value, "page 50 at=created_at id=id"
// builds the next cursor from the last row of a list, 201 is the status of something new. "picture(x)" has a picture as its body,
// "-" is an operation for apps alone.
// Behind the kind of data: -field is taken from the DesKilo app only, +field from certified apps only. In an answer "?" says that
// the value can be null.

/// `title:text(200)!` → the name and the type of a field.
(String, Map<String, Object?>) _field(String word) {
  final required = word.endsWith('!'), nullable = word.endsWith('?');
  final text = required || nullable ? word.substring(0, word.length - 1) : word;
  final at = text.indexOf(':');
  if (at < 1) throw FormatException('a field is name:type', word);
  final f = <String, Object?>{};
  var type = text.substring(at + 1);
  if (RegExp(r'^(.+)\[(\d+)\]$').firstMatch(type) case final m?) {
    f['list'] = int.parse(m[2]!);
    type = m[1]!;
  }
  final m = RegExp(r'^([a-z]+)(?:\((.*)\))?$').firstMatch(type);
  switch ((m?[1], m?[2])) {
    case (final t && ('uuid' || 'datetime' || 'date' || 'month' || 'object'), null):
      f['type'] = t;
    case ('bool', null):
      f['type'] = 'boolean';
    case ('text', final n):
      f['type'] = 'text';
      if (n != null) f['maxLength'] = int.parse(n);
    case ('int', final range):
      final [min, max] = (range ?? '..').split('..');
      f['type'] = 'integer';
      if (min != '') f['min'] = int.parse(min);
      if (max != '') f['max'] = int.parse(max);
    case ('enum', final values?):
      f['type'] = 'enum';
      f['values'] = values.split(',');
    default:
      throw FormatException('no such type', word);
  }
  if (required) f['required'] = true;
  if (nullable) f['nullable'] = true;
  return (text.substring(0, at), f);
}

Map<String, Object?> _fields(String text) => {
  for (final w in text.split(' '))
    if (w != '')
      if (_field(w) case (final name, final f)) name: f,
};

/// What the DesKilo app's request calls, and whether it may be sent again.
void _own(Map<String, Object?> op, String call, String method) {
  (op['for']! as List).add('own');
  if (RegExp(r'^picture\(([a-z]+)\)$').firstMatch(call) case final m?) {
    op['own'] = {'picture': m[1]};
    if (method != 'GET') op['write'] = 'again';
    return;
  }
  final m = RegExp(r'^([a-z_0-9]+)\(([^)]*)\)(.*)$').firstMatch(call);
  if (m == null) throw FormatException('no call', call);
  final own = <String, Object?>{'rpc': m[1]}, args = <String, String?>{};
  for (final pair in m[2]!.split(',')) {
    if (pair.trim() == '') continue;
    final [name, from] = pair.trim().split('=');
    args[name] = from == '' ? null : from;
  }
  if (args.isNotEmpty) own['args'] = args;
  if (RegExp(r'value ([a-z_]+)').firstMatch(m[3]!) case final v?) own['value'] = v[1];
  if (RegExp(r'page (\d+)((?: [a-z_]+=[a-z_]+)+)').firstMatch(m[3]!) case final p?) {
    own['page'] = {
      'size': int.parse(p[1]!),
      'from': {
        for (final pair in p[2]!.trim().split(' '))
          if (pair.split('=') case [final to, final column]) to: column,
      },
    };
  }
  op['own'] = own;
  if (args.containsValue(r'$key')) {
    op['write'] = 'once';
  } else if (method != 'GET') {
    op['write'] = 'again';
  }
}

/// Every operation of [text] by its id. Throws a [FormatException] for a line that does not fit.
Map<String, Map<String, Object?>> parseMeContract(String text) {
  final out = <String, Map<String, Object?>>{}, addresses = <String, String>{};
  for (final line in text.split('\n')) {
    if (line.trim() == '' || line.startsWith('#')) continue;
    final [id, address, inputs, call, ...more] = [for (final s in line.split('|')) s.trim()];
    final [method, path] = address.split(' ');
    final op = <String, Object?>{'id': id, 'method': method, 'path': '/v1$path', 'for': <String>[]};
    op['input'] = _fields(inputs.replaceAll(RegExp(r'\bcursor\b'), ''));
    if (inputs.split(' ').contains('cursor')) op['page'] = true;
    final input = op['input']! as Map<String, Object?>;
    for (final m in RegExp(r'\{([a-z_]+)\}').allMatches(path)) {
      if ((input[m[1]] as Map?)?['required'] != true) throw FormatException('${m[1]} is part of the address and must be given', id);
    }
    if (call != '-' && call != '- 201') _own(op, call, method);
    if (call.endsWith(' 201')) op['status'] = 201;
    if (more case [final apps, final answer]) {
      final [scope, ...only] = apps.split(' ');
      (op['for']! as List).add('apps');
      op['scope'] = scope;
      for (final o in only) {
        (input[o.substring(1)]! as Map)[o.startsWith('-') ? 'own_only' : 'apps_only'] = true;
      }
      if (method != 'GET') op['write'] = 'once';
      final list = RegExp(r'^([a-z]+)\[(.*)\]$').firstMatch(answer);
      op['answer'] = list == null ? _fields(answer) : {list[1]!: {'list': _fields(list[2]!)}};
    }
    final shape = '$method ${path.replaceAll(RegExp(r'\{[a-z_]+\}'), '{}')}';
    if (addresses[shape] case final other?) throw FormatException('$other answers at the same address', id);
    addresses[shape] = id;
    if (out[id] != null) throw FormatException('named twice', id);
    out[id] = op;
  }
  return out;
}
