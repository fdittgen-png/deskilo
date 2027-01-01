// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../codes/pg_code.dart';
import '../failure/app_failure.dart';
import 'redaction.dart';
import 'support_number.dart';

part 'trace_logger.g.dart';

/// Severity of a [TraceEntry].
enum TraceLevel { debug, info, warn, error }

/// #1135 — the connection dropped, rather than the app being wrong.
///
/// The database's own code decides when [error] carries one of the two
/// groups: a connection to the database that broke is one, a request the
/// server stopped and undid is not, although a gateway may quote "connection
/// refused" in its details. Everything else is read by its words
/// ([connectionDropped]).
bool isTransientNetworkFailure(Object? error) {
  if (error == null) return false;
  final code = _databaseCodeOf(error);
  if (PgCode.undidEverything.contains(code)) return false;
  return PgCode.connectionBroke(code) || connectionDropped(error);
}

/// The code the database gave [error], or null. A database error is read by
/// its text: its class belongs to the SDK, which this file stays free of (the
/// command-line tools use it).
String? _databaseCodeOf(Object error) => _failureCodeOf(error) ?? _codeInText.firstMatch('$error')?.group(1);

/// The code in the text of a database error: the first one, since its details,
/// which follow, may quote another.
final _codeInText = RegExp(r'\(message: .*?, code: (\w*)[,)]', dotAll: true);

/// Whether the words of [error] are those of a connection that dropped, and
/// nothing but its words: what may be sent again without asking.
///
/// Matched on the message because that is all these carry: `http`'s
/// `ClientException` and `dart:io`'s `SocketException` both reduce to a
/// sentence, and the sentence is the platform's. Deliberately narrow —
/// anything not recognisably a transport failure stays an error, because
/// a mis-classified real fault is far worse than a noisy list.
bool connectionDropped(Object? error) {
  if (error == null) return false;
  final text = error.toString().toLowerCase();
  const marks = [
    'clientexception',
    'socketexception',
    'connection abort',
    'connection closed',
    'connection reset',
    'connection refused',
    'failed host lookup',
    'network is unreachable',
    'operation timed out',
    'handshakeexception',
  ];
  return marks.any(text.contains);
}

/// Whether the words of [error] say that the server was never reached: nothing was sent. Every other lost connection
/// leaves open whether the server got the request and only its answer went missing; a browser says "Failed to fetch"
/// for both.
bool serverNeverReached(Object? error) {
  final text = '$error'.toLowerCase();
  const marks = ['failed host lookup', 'connection refused', 'network is unreachable', 'no route to host'];
  return connectionDropped(error) && marks.any(text.contains);
}

/// The code a converted failure kept (a refusal's, a database that did not
/// carry the request out), or null.
String? _failureCodeOf(Object error) => switch (error) {
  Refusal(:final code) || TransportFailure(:final code) => code,
  _ => null,
};

/// One diagnostic event captured by [TraceLogger] (#144).
class TraceEntry {
  const TraceEntry({
    required this.ts,
    required this.level,
    required this.area,
    required this.message,
    this.error,
    this.stack,
    this.errorType,
    this.errorCode,
    this.source,
    this.number,
  });

  final DateTime ts;
  final TraceLevel level;
  final String area;
  final String message;
  final String? error;
  final String? stack;

  /// #4416 — the error's kind (its runtime type) and the code it carried (a
  /// refusal's, a database error's): what an error report may say of it,
  /// where [error] is its text and may quote a person's data.
  final String? errorType;
  final String? errorCode;

  /// The name the program gives what failed: a provider's or a server function's. Never a class (a release build
  /// shortens those), a key or a value; null where the program has no name for it.
  final String? source;

  /// What the failure is found by when a person reads it out; null for a line that is no failure.
  final String? number;
}


/// Always-on, cheap error/warning trace with a bounded in-memory ring
/// buffer and lazy append-to-file persistence (#144).
///
/// File IO is strictly best-effort: any failure (missing directory,
/// full disk, sandbox denial) silently degrades the logger to memory-only.
/// Callers must never see an exception coming out of [log] or [clear].
class TraceLogger {
  TraceLogger({
    this._directoryProvider,
    this.capacity = 500,
    this.maxFileBytes = 512 * 1024,
    this.errorCodeOf = _failureCodeOf,
    this.serverNumberOf = _noServerNumber,
  });

  /// #4416 — the code an error carried (a refusal's, a database answer's),
  /// never its sentence. A plain logger reads a [Refusal]'s; the app's reads
  /// the database's too (`createAppTraceLogger`): this file stays free of the
  /// server client, so the command-line tools that reach it still run.
  final String? Function(Object error) errorCodeOf;

  /// The number a server function named for its failure, which is then the number here too. A plain logger knows none.
  final String? Function(Object error) serverNumberOf;
  static String? _noServerNumber(Object _) => null;

  /// Global fallback for call sites without a Riverpod ref (main-zone
  /// hooks, repositories). Set during bootstrap; defaults to a
  /// memory-only logger so early/test call sites always have a target.
  static TraceLogger instance = TraceLogger();

  /// File name inside the directory returned by the directory provider.
  static const fileName = 'deskilo-trace.log';

  final Future<Directory> Function()? _directoryProvider;
  final int capacity;
  final int maxFileBytes;

  final List<TraceEntry> _buffer = [];
  final _changes = StreamController<void>.broadcast();
  final _added = StreamController<TraceEntry>.broadcast();

  /// Serializes file appends/rotations/clears; also lets tests await IO.
  Future<void> _io = Future.value();

  /// Set once file IO has failed — the logger degrades to memory-only.
  bool _fileDisabled = false;

  /// Buffered entries, newest first (capped at [capacity]).
  List<TraceEntry> get entries => _buffer.reversed.toList(growable: false);

  /// Fires after every mutation (new entry or clear) — for the UI.
  Stream<void> get changes => _changes.stream;

  /// #4416 — every entry as it is recorded, for the error reporter.
  Stream<TraceEntry> get added => _added.stream;

  /// Completes when all file writes issued so far have settled.
  Future<void> flush() => _io;

  /// The numbers of the running hour, by what tells two faults apart.
  final Map<String, ({String number, DateTime at})> _numbers = {};

  /// The number of [error]. A [fault] that comes again within the hour keeps its first number: only its first report goes
  /// to the installation, and that one has to be found whichever time the person reads the number out. A server function
  /// that failed again names its own, which stands in its log.
  String? _numberOf(Object error, String fault) {
    final now = DateTime.now();
    _numbers.removeWhere((_, given) => now.difference(given.at) >= const Duration(hours: 1));
    final number = giveSupportNumber(error, server: serverNumberOf(error) ?? _numbers[fault]?.number);
    if (number != null) _numbers.putIfAbsent(fault, () => (number: number, at: now));
    return number;
  }

  /// Records an entry. Never throws; file persistence is fire-and-forget.
  /// [source] is the program's own name for what failed ([TraceEntry.source]).
  void log(
    TraceLevel level,
    String area,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? source,
  }) {
    final entry = TraceEntry(
      // real time in the whole of this file, whatever date a test business stands on: a trace says when the fault happened
      ts: DateTime.now().toUtc(),
      level: level,
      area: area,
      message: message,
      error: error?.toString(),
      stack: stackTrace?.toString(),
      errorType: error?.runtimeType.toString(),
      errorCode: error == null ? null : errorCodeOf(error),
      source: source,
      number: error == null || level.index < TraceLevel.warn.index
          ? null
          : _numberOf(error, '$area|${error.runtimeType}|${errorCodeOf(error)}|$stackTrace'),
    );
    _buffer.add(entry);
    if (_buffer.length > capacity) {
      _buffer.removeRange(0, _buffer.length - capacity);
    }
    _changes.add(null);
    _added.add(entry);
    _enqueue(() => _append(entry));
  }

  void warn(String area, String message,
          {Object? error, StackTrace? stackTrace}) =>
      log(TraceLevel.warn, area, message, error: error, stackTrace: stackTrace);

  /// #1153 — per area, how many transient network failures arrived in a
  /// row, and when the run began. One dropped connection is a tunnel;
  /// the sixth in ten minutes is a backend that is unreachable or
  /// misconfigured, and THAT belongs under Errors.
  final Map<String, ({int count, DateTime since})> _transientRuns = {};
  static const int _escalateAfter = 5;
  static const Duration _escalateWithin = Duration(minutes: 10);

  TraceLevel _levelFor(String area, Object? error) {
    if (!isTransientNetworkFailure(error)) {
      _transientRuns.remove(area);
      return TraceLevel.error;
    }
    final now = DateTime.now();
    final run = _transientRuns[area];
    final fresh = run == null || now.difference(run.since) > _escalateWithin;
    final count = fresh ? 1 : run.count + 1;
    _transientRuns[area] = (count: count, since: fresh ? now : run.since);
    return count >= _escalateAfter ? TraceLevel.error : TraceLevel.warn;
  }

  /// Records a failure, a single lost connection one level down; [source] as in [log].
  void error(String area, String message,
          {Object? error, StackTrace? stackTrace, String? source}) =>
      log(
        // #1135 — a lost connection is not a defect, and filing it as one
        // makes the Errors filter useless. In a field trace of 67
        // errors, 23 were `Software caused connection abort` from a
        // phone going through a tunnel — a third of the list, hiding the
        // two real crashes in it.
        //
        // Still recorded, in full, one level down: the Developer screen
        // has a Warnings+ filter and nothing is lost. What changes is
        // that ERROR comes to mean "the app is wrong" rather than "the
        // network was".
        _levelFor(area, error),
        area,
        message,
        error: error,
        stackTrace: stackTrace,
        source: source,
      );

  /// One line per entry:
  /// `2026-07-09T12:00:00.000Z ERROR money: message | error | stack`
  /// The stack keeps every frame but has its newlines escaped as `\n`
  /// so the log file stays strictly line-oriented.
  static String formatEntry(TraceEntry e) {
    final b = StringBuffer()
      ..write(e.ts.toIso8601String())
      ..write(' ')
      ..write(e.level.name.toUpperCase())
      ..write(' ')
      ..write(e.area)
      ..write(': ')
      ..write(e.message.replaceAll('\n', r'\n'));
    if (e.number != null) b.write(' | number ${e.number}');
    if (e.error != null) b.write(' | ${e.error!.replaceAll('\n', r'\n')}');
    if (e.stack != null) b.write(' | ${e.stack!.replaceAll('\n', r'\n')}');
    // #1240 — masked HERE, at the single point every entry passes
    // through on its way to the file and to the export. Redacting at
    // the call sites would mean trusting several hundred of them.
    return redactTraceLine(b.toString());
  }

  /// Full log content for export: the persisted file when present,
  /// otherwise the formatted in-memory buffer (oldest first).
  ///
  /// [header] lines are written first, each commented with `#`. The trace
  /// is per-DEVICE (#791): the log that matters for "a member could not
  /// check in" lives on that member's phone, and reaches whoever is
  /// debugging as a detached file. Without a stamp saying which app
  /// version and which workspace it came from, an exported trace is a
  /// wall of timestamps that cannot be tied to the report it answers.
  Future<String> exportContent({List<String> header = const []}) async {
    await flush();
    final prefix =
        header.isEmpty ? '' : '${header.map((l) => '# $l').join('\n')}\n';
    if (!_fileDisabled && _directoryProvider != null) {
      try {
        final file = await _file();
        if (file.existsSync()) return prefix + await file.readAsString();
      } on Object catch (e, st) {
        _disableFile(e, st);
      }
    }
    return prefix + _buffer.map(formatEntry).map((l) => '$l\n').join();
  }

  /// Empties the ring buffer and deletes the persisted file.
  Future<void> clear() async {
    _buffer.clear();
    _changes.add(null);
    _enqueue(() async {
      if (_fileDisabled || _directoryProvider == null) return;
      final file = await _file();
      if (file.existsSync()) await file.delete();
    });
    await flush();
  }

  Future<File> _file() async =>
      File('${(await _directoryProvider!()).path}${Platform.pathSeparator}'
          '$fileName');

  void _enqueue(Future<void> Function() task) {
    _io = _io.then((_) async {
      if (_fileDisabled || _directoryProvider == null) return;
      try {
        await task();
      } on Object catch (e, st) {
        _disableFile(e, st);
      }
    });
  }

  Future<void> _append(TraceEntry entry) async {
    if (_directoryProvider == null) return;
    final file = await _file();
    await file.writeAsString(
      '${formatEntry(entry)}\n',
      mode: FileMode.append,
      flush: true,
    );
    if (file.lengthSync() > maxFileBytes) await _rotate(file);
  }

  /// Size cap: rewrite the file keeping only the newest half of its lines.
  Future<void> _rotate(File file) async {
    final lines = file
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty)
        .toList(growable: false);
    final kept = lines.sublist(lines.length ~/ 2);
    await file.writeAsString(
      kept.map((l) => '$l\n').join(),
      flush: true,
    );
  }

  void _disableFile(Object e, StackTrace st) {
    // Deliberately memory-only from here on: trace persistence must never
    // take the app down or spam retries. The failure itself stays visible
    // in the buffer.
    if (_fileDisabled) return;
    _fileDisabled = true;
    _buffer.add(
      TraceEntry(
        ts: DateTime.now().toUtc(),
        level: TraceLevel.warn,
        area: 'trace',
        message: 'trace file persistence disabled',
        error: e.toString(),
        stack: st.toString(),
      ),
    );
    _changes.add(null);
  }
}

/// App-wide trace logger. Bootstrap replaces [TraceLogger.instance] with a
/// file-backed logger before `runApp`; this provider simply exposes it so
/// widgets and tests share one injection point.
@Riverpod(keepAlive: true)
TraceLogger traceLogger(Ref ref) => TraceLogger.instance;
