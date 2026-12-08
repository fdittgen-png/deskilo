// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- where a form's time goes, measured on the device. A form is the route pattern the router matched (never
// the ids filled into it); its time is from its opening until its first frame has shown and every provider it started
// loading has answered. Beside it, the spans it waited for: a provider's load, a server call, a named task (a PDF, an
// export), a slow frame. Spans shorter than the installation's shortest kept are not recorded, a form's own time always
// is. What leaves the device is cleaned here first and again by the server (1127 trace_clean).
//
// Pure Dart: the clock is given, nothing here reads the device.
import 'package:meta/meta.dart' show visibleForTesting;

/// What was measured.
enum TimingKind {
  screen,
  provider,
  rpc,
  task,
  frame,

  /// A kind a newer app sent that this one does not know; never recorded here.
  unknown;

  /// The kind [wire] names, as the server sends it back; [unknown] for one this app does not know.
  static TimingKind of(String wire) =>
      values.firstWhere((k) => k.name == wire, orElse: () => unknown);
}

/// One measured span of a form.
class TimingSpan {
  const TimingSpan({
    required this.route,
    required this.kind,
    required this.label,
    required this.startedMs,
    required this.durationMs,
  });

  final String route;
  final TimingKind kind;
  final String label;

  /// From the form's opening.
  final int startedMs;
  final int durationMs;

  Map<String, Object> toJson() => {
    'route': route,
    'kind': kind.name,
    'label': label,
    'started_ms': startedMs,
    'duration_ms': durationMs,
  };
}

final _email = RegExp(r'[^@\s/]+@[^@\s/]+');
final _uuid = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
);
final _digits = RegExp(r'[0-9]{3,}');
final _other = RegExp(r'[^A-Za-z0-9_.:/ -]');

@visibleForTesting
/// [text] without its query or fragment, with every e-mail, uuid and run of three digits or more replaced, and nothing
/// but letters, digits and `_ . : / -` and spaces left, cut to [max]: the server's trace_clean, applied before sending.
String cleanTimingText(String text, int max) {
  final cut = text.split('?').first.split('#').first;
  final clean = cut
      .replaceAll(_email, ':email')
      .replaceAll(_uuid, ':id')
      .replaceAll(_digits, ':n')
      .replaceAll(_other, '')
      .trim();
  return clean.length <= max ? clean : clean.substring(0, max);
}

/// The longest a form is waited for before its time is recorded as it stands.
const _formCapMs = 600000;

/// The spans of the forms opened, collected until they are taken away.
class TimingRecorder {
  TimingRecorder({
    required this.now,
    required this.minMs,
    this.capacity = 2000,
  });

  /// The clock, and the shortest span kept (the installation's trace.timing_min_ms).
  final DateTime Function() now;
  final int Function() minMs;

  /// The most spans kept waiting to be sent; older ones go first when it is reached.
  final int capacity;

  final _spans = <TimingSpan>[];
  String? _route;
  DateTime? _opened;
  bool _shown = false;
  bool _done = false;
  int _pending = 0;
  final _loading = <Object, DateTime>{};

  /// The form now open, its pattern.
  String? get route => _route;

  /// How many spans wait to be sent.
  int get waiting => _spans.length;

  int _ms(DateTime at) =>
      at.difference(_opened!).inMilliseconds.clamp(0, _formCapMs);

  void _add(TimingKind kind, String label, int startedMs, int durationMs) {
    final route = _route;
    if (route == null) return;
    if (kind != TimingKind.screen && durationMs < minMs()) return;
    if (_spans.length >= capacity) _spans.removeAt(0);
    _spans.add(
      TimingSpan(
        route: cleanTimingText(route, 120),
        kind: kind,
        label: cleanTimingText(label, 80),
        startedMs: startedMs,
        durationMs: durationMs.clamp(0, _formCapMs),
      ),
    );
  }

  /// A form [pattern] opens: the one before, if still waiting, is recorded as it stands.
  void open(String pattern) {
    if (pattern == _route) return;
    _close();
    _route = pattern;
    _opened = now();
    _shown = false;
    _done = false;
    _pending = 0;
    _loading.clear();
  }

  /// The open form's first frame has shown.
  void shown() {
    if (_route == null || _shown) return;
    _shown = true;
    _settle();
  }

  /// [provider] started loading for the open form.
  void loading(Object provider) {
    if (_route == null || _loading.containsKey(provider)) return;
    _loading[provider] = now();
    _pending++;
  }

  /// [provider], named [name], answered.
  void loaded(Object provider, String name) {
    final since = _loading.remove(provider);
    if (since == null) return;
    _pending--;
    _add(
      TimingKind.provider,
      name,
      _ms(since),
      now().difference(since).inMilliseconds,
    );
    _settle();
  }

  /// A span of [kind] named [label] that began at [since] and ended now.
  void span(TimingKind kind, String label, DateTime since) {
    if (_route == null) return;
    _add(kind, label, _ms(since), now().difference(since).inMilliseconds);
  }

  /// A slow frame of [durationMs], [label] its slower part (build or raster).
  void frame(String label, int durationMs) {
    if (_route == null) return;
    final at = now().subtract(Duration(milliseconds: durationMs));
    _add(
      TimingKind.frame,
      label,
      _ms(at.isBefore(_opened!) ? _opened! : at),
      durationMs,
    );
  }

  // The form's own time, once it has shown and nothing it loads is still waited for.
  void _settle() {
    if (!_shown || _pending > 0 || _done) return;
    _done = true;
    _add(TimingKind.screen, '', 0, _ms(now()));
  }

  void _close() {
    // left before everything it loads answered: its time as it stands
    if (_route != null && _shown && !_done) {
      _add(TimingKind.screen, 'left', 0, _ms(now()));
    }
  }

  /// Every span waiting, taken away to be sent; at most [max].
  List<TimingSpan> take(int max) {
    final n = max < _spans.length ? max : _spans.length;
    final out = _spans.sublist(0, n);
    _spans.removeRange(0, n);
    return out;
  }
}
