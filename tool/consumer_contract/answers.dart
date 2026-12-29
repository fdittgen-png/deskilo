// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of a consumer contract that says how answers are read: for each
// server function the readers of its answer, and for each reader the paths it
// reads (`available`, `sends[].id`; `prices.*` is a value whose names within
// are data, or are read where the walk does not follow).
import 'answer_values.dart';
import 'answer_walk.dart';
import 'extract.dart';
import 'source_tree.dart';

/// What became of the answers of one tree.
class AnswerBook {
  AnswerBook(this.calls);

  /// Every call of the tree.
  final List<AnswerCall> calls;

  /// The functions with a call whose answer goes where the walk does not
  /// follow, each with the reasons.
  Map<String, Set<String>> get notFollowed => {
    for (final fn in _sorted(calls.where((c) => c.lost.isNotEmpty).map((c) => c.function)))
      fn: {
        for (final c in calls)
          if (c.function == fn) ...c.lost,
      },
  };

  /// By function and reader the paths that are read.
  Map<String, Map<String, List<String>>> get paths {
    final all = <String, Map<String, Set<String>>>{};
    for (final c in calls) {
      for (final r in c.paths.entries) {
        all.putIfAbsent(c.function, () => {}).putIfAbsent(r.key, () => {}).addAll(r.value);
      }
    }
    return {
      for (final fn in _sorted(all.keys))
        fn: {
          for (final reader in _sorted(all[fn]!.keys)) reader: _sorted(all[fn]![reader]!),
        },
    };
  }

  /// The sections of the contract.
  Map<String, Object?> toJson() => {
    'answers': paths,
    'answers_not_followed': notFollowed.keys.toList(),
  };

  static List<String> _sorted(Iterable<String> names) => names.toSet().toList()..sort();
}

/// Follows every call of [contract], which was extracted from [tree], to the
/// readers of its answer.
AnswerBook followAnswers(SourceTree tree, ConsumerContract contract) {
  final callers = {
    for (final f in contract.functions.values)
      for (final s in f.sites) _pathOf(s),
    for (final s in contract.rpcCalls) _pathOf(s),
  };
  final walk = AnswerWalk(tree, declaredAt: contract.declaredAt, callers: callers);
  (callers.toList()..sort()).forEach(walk.enter);
  _enterReadersOf(walk, callers);
  // A comment names what a helper calls when nothing says who calls the
  // helper; where the walk saw the names themselves, it is not needed.
  final calls = [
    for (final c in walk.calls.values)
      if (!walk.named.contains(c.site)) c,
  ];
  for (final MapEntry(key: member, value: wires) in walk.handedOn.entries) {
    if (walk.entered.contains(member)) continue;
    for (final w in wires) {
      w.call.lost.add('returned as it came by ${member.split('#').last}');
    }
  }
  for (final c in calls.where((c) => c.vanished)) {
    c.lost.add('nobody seen to take the answer');
  }
  // A place that names a function and that the walk never saw call it.
  final met = {for (final c in calls) '${c.function}@${_pathOf(c.site)}'};
  final unnamed = {
    for (final s in contract.rpcCalls)
      if (!walk.named.contains(s)) _pathOf(s),
  };
  final calling = {for (final s in contract.rpcCalls) _pathOf(s)};
  for (final f in contract.functions.values) {
    for (final path in f.sites.map(_pathOf).toSet()) {
      // Where every call of the file is known by name, another name in it is
      // a text: a label, a key of a cache.
      if (calling.contains(path) && !unnamed.contains(path)) continue;
      if (met.contains('${f.name}@$path')) continue;
      calls.add(AnswerCall(f.name, '$path:0')..lost.add('named in $path, no call of it seen'));
    }
  }
  // A name put together, or handed to a helper of another file, is a call of
  // the release as well.
  for (final c in calls) {
    contract.functions.putIfAbsent(c.function, () => CalledFunction(c.function)).sites.add(c.site);
  }
  return AnswerBook(calls);
}

/// Enters what calls the members that hand an answer on: other files that can
/// reach the object, and the members of objects that were given the call as
/// code.
void _enterReadersOf(AnswerWalk walk, Set<String> callers) {
  final things = <String>{};
  final done = <String>{};
  // Each round may find a member that hands the answer on once more.
  for (var round = 0; round < 6; round++) {
    final made = [
      for (final t in walk.made.entries)
        if (things.add(t.key)) t.value,
    ];
    for (final thing in made) {
      walk.enterThing(thing);
    }
    final wanted = [
      for (final m in {...walk.handedOn.keys, ...walk.helpers})
        if (done.add(m)) ?_Handing.of(m, walk.tree),
    ];
    if (made.isEmpty && wanted.isEmpty) return;
    if (wanted.isEmpty) continue;
    for (final p in walk.tree.paths) {
      if (callers.contains(p)) continue;
      final text = walk.tree.text(p);
      for (final m in wanted) {
        if (m.call.hasMatch(text) && m.ways.hasMatch(text)) walk.enter(p, naming: m.call);
      }
    }
  }
}

/// A member another file may call to get at an answer.
class _Handing {
  _Handing(this.call, this.ways);

  /// The member `path#Class.name` of [tree]; null for one no other file sees.
  static _Handing? of(String member, SourceTree tree) {
    if (!member.contains('#')) return null;
    final [path, name] = member.split('#');
    final [type, method] = name.contains('.') ? name.split('.') : ['', name];
    if (method.isEmpty || method.startsWith('_') || method == 'new') return null;
    final call = RegExp('\\b${RegExp.escape(method)}\\b');
    final owner = tree.declarations(path)[type];
    if (owner is! DeclaredType) return _Handing(call, call);
    final ways = tree.waysTo(owner).map(RegExp.escape).join('|');
    return _Handing(call, RegExp('\\b(?:$ways)(?:Provider)?\\b'));
  }

  /// Its name in a text, and the names by which its object is reached.
  final RegExp call;
  final RegExp ways;
}

String _pathOf(String site) => site.substring(0, site.lastIndexOf(':'));
