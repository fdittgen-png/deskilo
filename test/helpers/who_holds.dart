// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who holds an object that should be gone, in words for the message of a failing test. The VM service would answer that with
// getRetainingPath, but flutter test starts its processes without the service (--disable-vm-service), and it cannot be
// switched on from inside. A process can always write down its own memory, though, so the path is read from there.
import 'dart:convert';
import 'dart:developer' show NativeRuntime;
import 'dart:io';
import 'dart:typed_data';

/// Above this size the written memory is not read: the reader takes about twice the size, and a runner that runs out of memory
/// says nothing at all.
const _readable = 1024 * 1024 * 1024;

/// For each object of [built] that is still there: its name and the path of holders that keeps it, the nearest one first.
/// It is meant for a test that fails anyway: writing and reading the memory takes seconds to a minute.
Future<String> whoHolds(Map<String, WeakReference<Object>> built) async {
  final wanted = _stillThere(built);
  if (wanted.isEmpty) return 'Nobody holds any of them any more.';
  final folder = Directory.systemTemp.createTempSync('who_holds');
  try {
    final file = File('${folder.path}/memory');
    NativeRuntime.writeHeapSnapshotToFile(file.path);
    final size = file.lengthSync();
    if (size > _readable) return 'Who holds them was not read: the memory written down has ${size ~/ (1024 * 1024)} MB.';
    final memory = WrittenMemory(file.readAsBytesSync());
    return [
      for (final w in wanted) '${w.name} (${w.kind}) is held by\n${memory.holdersOf(w.kind, w.hash).map((h) => '    $h').join('\n')}',
    ].join('\n');
  } on Object catch (e) {
    // the test that asks is about to fail with its own message, which must not get lost behind this one
    return 'Who holds them could not be read: $e';
  } finally {
    folder.deleteSync(recursive: true);
  }
}

/// The objects of [built] that are still there, by what finds them again in the written memory. It is a function of its own
/// because its variables are gone when it returns: in [whoHolds] they would hold the objects themselves.
List<({String name, String kind, int hash})> _stillThere(Map<String, WeakReference<Object>> built) => [
  for (final MapEntry(:key, :value) in built.entries)
    if (value.target case final Object there) (name: key, kind: '${there.runtimeType}', hash: identityHashCode(there)),
];

/// The test files that ran before [file] in the same process, in their order; empty when [file] runs alone. [declared] is the
/// stack at the time its main declared its tests: in a bundle the entrypoint stands on it (tool/test_bundles/scan.dart), and
/// the entrypoint names its files in the order in which they run.
List<String> filesBefore(String file, StackTrace declared) {
  final at = RegExp(r'file://(/\S*/test_bundles/\w+\.dart)').firstMatch('$declared')?[1];
  if (at == null) return const [];
  final all = [for (final m in RegExp("group\\('([^']+)'").allMatches(File(at).readAsStringSync())) m[1]!];
  return all.sublist(0, all.indexOf(file).clamp(0, all.length));
}

/// The memory of a process as NativeRuntime.writeHeapSnapshotToFile writes it: every object with its class, what it refers to
/// and the number identityHashCode gives for it. The format is the one of the Dart VM (runtime/vm/service/heap_snapshot.md).
class WrittenMemory {
  /// Reads [_bytes]. Lists of plain numbers only, because there are millions of objects.
  WrittenMemory(this._bytes) {
    const magic = 'dartheap';
    if (_bytes.length < magic.length || latin1.decode(Uint8List.sublistView(_bytes, 0, magic.length)) != magic) {
      throw const FormatException('this is no memory written by the Dart VM');
    }
    _at = magic.length;
    _number(); // flags
    _skipText(); // the name of the isolate
    for (var i = 0; i < 3; i++) {
      _number(); // three sizes
    }
    _readClasses();
    _readObjects();
    for (var left = _number(); left > 0; left--) {
      _number(); // memory outside the heap: the object, the size and the name
      _number();
      _skipText();
    }
    _hashesAt = _at;
  }

  final Uint8List _bytes;

  /// Where the reader stands in [_bytes].
  int _at = 0;

  /// Where the numbers of identityHashCode begin, one for each object.
  late final int _hashesAt;

  /// The classes by their number; number 0 is the root, from which everything that stays can be reached.
  final _classes = <({String name, String library, Map<int, String> fields})>[
    (name: 'the process', library: '', fields: const {}),
  ];

  // By the number of the object, from 1 on: its class, where its own data stands, and where its references begin in [_to].
  late final Uint32List _classOf, _dataAt, _first, _to;

  /// The next whole number: seven bits in each byte, the lowest first.
  int _number() {
    var value = 0;
    for (var shift = 0; ; shift += 7) {
      final part = _bytes[_at++];
      value |= (part & 0x7F) << shift;
      if (part < 0x80) return value;
    }
  }

  /// Passes over the next text.
  void _skipText() {
    final length = _number();
    _at += length;
  }

  /// The next text.
  String _text() {
    final length = _number();
    _at += length;
    return utf8.decode(Uint8List.sublistView(_bytes, _at - length, _at), allowMalformed: true);
  }

  /// Reads the names of the classes and of their fields.
  void _readClasses() {
    for (var left = _number(); left > 0; left--) {
      _number();
      final name = _text();
      _skipText(); // the name of the library; its address says more
      final library = _text();
      _skipText();
      final fields = <int, String>{};
      for (var more = _number(); more > 0; more--) {
        _number();
        final place = _number();
        fields[place] = _text();
        _skipText();
      }
      _classes.add((name: name, library: library, fields: fields));
    }
  }

  /// Reads what each object is and what it refers to.
  void _readObjects() {
    _to = Uint32List(_number());
    final count = _number();
    _classOf = Uint32List(count + 1);
    _dataAt = Uint32List(count + 1);
    _first = Uint32List(count + 2);
    var next = 0;
    for (var object = 1; object <= count; object++) {
      _classOf[object] = _number();
      _number(); // its size
      _dataAt[object] = _at;
      _skipData();
      _first[object] = next;
      for (var left = _number(); left > 0; left--) {
        _to[next++] = _number();
      }
    }
    _first[count + 1] = next;
  }

  /// Passes over the value of a number, a text or the like.
  void _skipData() {
    switch (_number()) {
      case 0 || 1: // nothing, null
        break;
      case 2: // true or false
        _at++;
      case 3 || 7: // a whole number, a length
        _number();
      case 4: // a number with a fraction
        _at += 8;
      case 5: // a text of one byte to a letter, perhaps cut short
        _number();
        _skipText();
      case 6: // and one of two
        _number();
        final letters = _number();
        _at += 2 * letters;
      case 8: // the name of a function or of a class
        _skipText();
      case final other:
        throw FormatException('a value of the unknown kind $other', null, _at);
    }
  }

  /// The holders of the object of the class [kind] whose identityHashCode is [hash], the nearest one first, up to the process
  /// itself, on the shortest way.
  List<String> holdersOf(String kind, int hash) {
    final object = _find(kind.split('<').first, hash);
    if (object == null) return const ['nobody: it was let go while the memory was written down, it was only late'];
    for (final throughWeak in const [false, true]) {
      final from = _reached(object, throughWeak: throughWeak);
      if (from == null) continue;
      return [
        if (throughWeak) '(only on a way through an Expando or a weak entry)',
        for (var at = object; from[at] != 0; at = from[at]) _holder(from[at], at),
      ];
    }
    return const ['nobody: the process reaches it no more, it was only not cleared away yet'];
  }

  /// The number of the object of the class [name] with [hash], or null.
  int? _find(String name, int hash) {
    _at = _hashesAt;
    for (var object = 1; object < _classOf.length; object++) {
      if (_number() == hash && _classes[_classOf[object]].name == name) return object;
    }
    return null;
  }

  /// Whether the object holds weakly what it refers to, so that it is no holder.
  bool _isWeak(int object) => const {
    'WeakReference',
    'WeakProperty',
    'WeakArray',
    'FinalizerEntry',
  }.contains(_classes[_classOf[object]].name.replaceFirst('_', ''));

  /// Goes from the process outwards until it reaches [object]: for each object passed the one it was reached from, or null when
  /// there is no way. What is held weakly is passed through only with [throughWeak]; a WeakReference never is.
  Uint32List? _reached(int object, {required bool throughWeak}) {
    const root = 1;
    final from = Uint32List(_classOf.length);
    final line = Uint32List(_classOf.length)..[0] = root;
    for (var next = 0, end = 1; next < end; next++) {
      final holder = line[next];
      if (_isWeak(holder) && !(throughWeak && !_classes[_classOf[holder]].name.endsWith('WeakReference'))) continue;
      for (var i = _first[holder]; i < _first[holder + 1]; i++) {
        final held = _to[i];
        if (held <= root || from[held] != 0) continue;
        from[held] = holder;
        if (held == object) return from;
        line[end++] = held;
      }
    }
    return null;
  }

  /// [holder] in words: its class with the file it is from, the field that refers to [held] and, for a function, its name.
  String _holder(int holder, int held) {
    final what = _classes[_classOf[holder]];
    var place = 0;
    while (_to[_first[holder] + place] != held) {
      place++;
    }
    final field = what.fields[place];
    final function = what.name == '_Closure' || what.name == 'Closure' ? _functionOf(holder) : _nameOf(holder);
    return [
      what.name,
      if (field != null) '.$field',
      if (function != null) ' "$function"',
      if (what.library.isNotEmpty) ' (${what.library})',
    ].join();
  }

  /// The name of the function that [closure] is, or null.
  String? _functionOf(int closure) {
    for (var i = _first[closure]; i < _first[closure + 1]; i++) {
      if (_classes[_classOf[_to[i]]].name == 'Function') return _nameOf(_to[i]);
    }
    return null;
  }

  /// The name that stands in [object] when it is a function, a field or a class, or null.
  String? _nameOf(int object) {
    _at = _dataAt[object];
    return _number() == 8 ? _text() : null;
  }
}
