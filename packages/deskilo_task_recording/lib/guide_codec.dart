// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one codec and validator for guides. What a guide may name is the
// host's: its actions and its pages are handed in.
//
// An imported guide is untrusted. Refused: oversized or non-JSON text,
// another format, a newer schema, unknown keys anywhere, too many steps,
// a duplicate or malformed step id, overlong text or control
// characters, an outcome its action does not declare, an expectation on
// a non-command, recovery anywhere but under a command, recovery inside
// recovery (no depth, so no cycle), and an unknown protected category.
// A step naming an action this build does not know keeps the guide
// readable but not runnable: an older client may show the words, never
// guide through unknown semantics.
//
// Schema 2 adds a perform step's `target` (the control
// or screen, as the recorder names it) and `label` (the app message it
// shows). Schema 1 guides read unchanged. A target the action does not
// list is refused for a strict action; for a soft one (the generic layer,
// whose vocabulary grows) the step becomes manual. A label that is not one of
// the host's message keys is dropped.

import 'dart:convert';

import 'action_catalogue.dart';
import 'page_catalogue.dart';
import 'task_guide.dart';

/// Why a file is no guide, or not one that can be followed.
enum GuideIssueCode {
  tooLarge,
  notJson,
  wrongFormat,
  unsupportedSchema,
  unknownKey,
  badValue,
  tooMany,
  tooLong,
  duplicateId,
  inconsistent,
  unknownAction,
}

/// One thing that is wrong in a file, and where.
class GuideIssue {
  const GuideIssue(this.code, this.path, {this.fatal = true});
  final GuideIssueCode code;
  final String path;
  final bool fatal;

  @override
  String toString() => '${code.name} at $path';
}

/// Told of a file that was refused for [issue], with what was thrown; the host
/// notes it where it keeps such things.
typedef GuideRefusalObserver =
    void Function(GuideIssue issue, Object error, StackTrace stackTrace);

/// What reading a file came to: the guide, or why there is none.
class GuideDecodeResult {
  const GuideDecodeResult(this.guide, this.issues);
  final TaskGuide? guide;
  final List<GuideIssue> issues;

  bool get accepted => guide != null;
  bool get runnable => accepted && issues.isEmpty;
}

/// [g] as the map a file holds.
Map<String, Object?> encodeGuide(TaskGuide g) => {
  'format': taskGuideFormat,
  'schema_version': g.schemaVersion,
  'action_contract_version': g.actionContractVersion,
  if (g.title != null) 'title': g.title,
  if (g.sourceDigest != null) 'source_digest': g.sourceDigest,
  'steps': [for (final s in g.steps) _encodeGuideStep(s)],
};

Map<String, Object?> _encodeGuideStep(GuideStep s) => {
  'id': s.id,
  'kind': s.kind.wire,
  if (s.action != null) 'action': s.action,
  if (s.expectedOutcomes.isNotEmpty)
    'expected_outcomes': (s.expectedOutcomes.toList()..sort()),
  if (s.text != null) 'text': s.text,
  if (s.optional) 'optional': true,
  if (s.manualCategory != null) 'manual_category': s.manualCategory!.wire,
  if (s.target != null) 'target': s.target,
  if (s.label != null) 'label': s.label,
  if (s.destination != null) 'destination': s.destination,
  if (s.anchor != null) 'anchor': s.anchor,
  if (s.recovery.isNotEmpty)
    'recovery': [for (final r in s.recovery) _encodeGuideStep(r)],
};

/// [g] as the text of a file.
String encodeGuideText(TaskGuide g) =>
    const JsonEncoder.withIndent('  ').convert(encodeGuide(g));

/// How a file names a step of the guide, and how a step of a recovery.
final _stepId = RegExp(r'^g[1-9][0-9]{0,2}$');
final _adviceId = RegExp(r'^g[1-9][0-9]{0,2}r[1-9]$');
final _digest = RegExp(r'^[0-9a-f]{64}$');
final _control = RegExp(r'[\u0000-\u0008\u000B-\u001F\u007F]');

/// Reads the guide in [text], as far as it names actions of [registry] and
/// [pages] the host has.
GuideDecodeResult decodeGuideText(
  String text, {
  required ActionRegistry registry,
  required PageCatalogue pages,
  GuideLimits limits = const GuideLimits(),
  GuideRefusalObserver? onRefused,
}) {
  if (utf8.encode(text).length > limits.maxBytes) {
    return const GuideDecodeResult(null, [
      GuideIssue(GuideIssueCode.tooLarge, r'$'),
    ]);
  }
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException catch (e, st) {
    const issue = GuideIssue(GuideIssueCode.notJson, r'$');
    onRefused?.call(issue, e, st);
    return const GuideDecodeResult(null, [issue]);
  }
  return _GuideDecoder(registry, pages, limits, onRefused).root(json);
}

/// Reads one file, and keeps what it found wrong on the way.
class _GuideDecoder {
  _GuideDecoder(this.registry, this.pages, this.limits, this.onRefused);
  final ActionRegistry registry;
  final PageCatalogue pages;
  final GuideLimits limits;
  final GuideRefusalObserver? onRefused;
  final issues = <GuideIssue>[];
  final ids = <String>{};

  /// What the file's header said: older schemas have no record page and no
  /// anchor, and a file that has one is refused as before.
  int _schema = 1;

  GuideDecodeResult _refuse(GuideIssueCode code, String path) {
    issues.add(GuideIssue(code, path));
    return GuideDecodeResult(null, issues);
  }

  String? _text(Object? v, int max, String path) {
    if (v == null) return null;
    if (v is! String || _control.hasMatch(v)) {
      throw _Refusal(GuideIssueCode.badValue, path);
    }
    if (v.length > max) throw _Refusal(GuideIssueCode.tooLong, path);
    return v;
  }

  GuideDecodeResult root(Object? json) {
    if (json is! Map) return _refuse(GuideIssueCode.badValue, r'$');
    if (json['format'] != taskGuideFormat) {
      return _refuse(GuideIssueCode.wrongFormat, 'format');
    }
    final v = json['schema_version'];
    if (v is! int || v < 1 || v > taskGuideSchemaVersion) {
      return _refuse(GuideIssueCode.unsupportedSchema, 'schema_version');
    }
    _schema = v;
    const keys = {
      'format',
      'schema_version',
      'action_contract_version',
      'title',
      'source_digest',
      'steps',
    };
    if (!json.keys.every(keys.contains)) {
      return _refuse(GuideIssueCode.unknownKey, r'$');
    }
    try {
      final contract = json['action_contract_version'];
      if (contract is! int || contract < 1) {
        throw const _Refusal(
          GuideIssueCode.badValue,
          'action_contract_version',
        );
      }
      final digest = json['source_digest'];
      if (digest != null && (digest is! String || !_digest.hasMatch(digest))) {
        throw const _Refusal(GuideIssueCode.badValue, 'source_digest');
      }
      final title = _text(json['title'], limits.maxTitleLength, 'title');
      final raw = json['steps'];
      if (raw is! List) throw const _Refusal(GuideIssueCode.badValue, 'steps');
      if (raw.length > limits.maxSteps) {
        throw const _Refusal(GuideIssueCode.tooMany, 'steps');
      }
      final steps = [
        for (var i = 0; i < raw.length; i++)
          _step(raw[i], 'steps[$i]', inRecovery: false),
      ];
      return GuideDecodeResult(
        TaskGuide(
          actionContractVersion: contract,
          title: title,
          sourceDigest: digest as String?,
          steps: steps,
        ),
        issues,
      );
    } on _Refusal catch (r, st) {
      onRefused?.call(GuideIssue(r.code, r.path), r, st);
      return _refuse(r.code, r.path);
    }
  }

  /// The list that the step [raw] holds under [key]; empty without one.
  List<Object?> _list(Map<Object?, Object?> raw, String key, String path) {
    final value = raw[key] ?? const <Object?>[];
    return value is List
        ? value
        : throw _Refusal(GuideIssueCode.badValue, path);
  }

  /// The page a step names, as far as the file's schema knows such pages.
  String? _destination(Object? raw, String path) {
    if (raw == null) return null;
    if (raw is String &&
        pages.holds(raw) &&
        (_schema >= 4 || !isPagePattern(raw))) {
      return raw;
    }
    throw _Refusal(GuideIssueCode.badValue, '$path.destination');
  }

  /// The control that starts the command [spec]. One this build does not
  /// know is left out: the step then points at nothing.
  String? _anchor(Object? raw, ActionSpec spec, String path) {
    if (raw == null) return null;
    if (raw is! String || !spec.isCommand) {
      throw _Refusal(GuideIssueCode.inconsistent, '$path.anchor');
    }
    return registry.namesControl(raw) ? raw : null;
  }

  /// The step [raw] at [path]; [inRecovery] for the advice under a command.
  GuideStep _step(Object? raw, String path, {required bool inRecovery}) {
    if (raw is! Map) throw _Refusal(GuideIssueCode.badValue, path);
    final keys = {
      'id',
      'kind',
      'action',
      'expected_outcomes',
      'text',
      'optional',
      'manual_category',
      'recovery',
      'target',
      'label',
      'destination',
      if (_schema >= 4) 'anchor',
    };
    if (!raw.keys.every(keys.contains)) {
      throw _Refusal(GuideIssueCode.unknownKey, path);
    }
    final id = _stepName(raw['id'], path, inRecovery: inRecovery);
    final kind = GuideStepKind.fromWire(raw['kind']);
    if (kind == null) throw _Refusal(GuideIssueCode.badValue, '$path.kind');
    final destination = _destination(raw['destination'], path);
    final text = _text(raw['text'], limits.maxTextLength, '$path.text');
    final optional = raw['optional'] ?? false;
    if (optional is! bool) {
      throw _Refusal(GuideIssueCode.badValue, '$path.optional');
    }
    final said = GuideStep(
      id: id,
      kind: kind,
      text: text,
      optional: optional,
      manualCategory: _category(raw['manual_category'], kind, path),
      destination: destination,
    );
    final asked = _asked(raw, path);
    if (kind == GuideStepKind.perform) {
      return _perform(said, asked, path, inRecovery: inRecovery);
    }
    if (!asked.isNothing) throw _Refusal(GuideIssueCode.inconsistent, path);
    return said;
  }

  /// The id [raw] of a step, spelled for its place and used only once.
  String _stepName(Object? raw, String path, {required bool inRecovery}) {
    if (raw is! String || !(inRecovery ? _adviceId : _stepId).hasMatch(raw)) {
      throw _Refusal(GuideIssueCode.badValue, '$path.id');
    }
    if (!ids.add(raw)) throw _Refusal(GuideIssueCode.duplicateId, '$path.id');
    return raw;
  }

  /// The kind of protected screen a manual step stands for.
  ProtectedSurface? _category(Object? raw, GuideStepKind kind, String path) {
    if (raw == null) return null;
    final category = ProtectedSurface.fromWire(raw);
    if (category == null || kind != GuideStepKind.manual) {
      throw _Refusal(GuideIssueCode.inconsistent, '$path.manual_category');
    }
    return category;
  }

  /// What the step [raw] says is to be done, before anybody asks whether the
  /// host knows it.
  _Asked _asked(Map<Object?, Object?> raw, String path) {
    final expected = _list(raw, 'expected_outcomes', path);
    final recovery = _list(raw, 'recovery', path);
    final target = raw['target'];
    final label = raw['label'];
    if (target is! String? || label is! String?) {
      throw _Refusal(GuideIssueCode.badValue, path);
    }
    return _Asked(
      action: raw['action'],
      expected: expected,
      recovery: recovery,
      target: target,
      label: label,
      anchor: raw['anchor'],
    );
  }

  /// The step [said] with what is [asked] of the reader, as far as the host
  /// knows the action; an unknown one keeps the words alone.
  GuideStep _perform(
    GuideStep said,
    _Asked asked,
    String path, {
    required bool inRecovery,
  }) {
    final action = asked.action;
    if (action is! String) {
      throw _Refusal(GuideIssueCode.badValue, '$path.action');
    }
    final spec = registry.action(action);
    if (spec == null) {
      // Readable, not runnable: the words stay, the semantics do not run.
      issues.add(
        GuideIssue(GuideIssueCode.unknownAction, '$path.action', fatal: false),
      );
      return GuideStep(
        id: said.id,
        kind: GuideStepKind.manual,
        destination: said.destination,
        text: said.text,
      );
    }
    final expected = _expected(asked.expected, spec, path);
    if (asked.recovery.isNotEmpty && (inRecovery || !spec.isCommand)) {
      throw _Refusal(GuideIssueCode.inconsistent, '$path.recovery');
    }
    if (asked.recovery.length > limits.maxRecoverySteps) {
      throw _Refusal(GuideIssueCode.tooMany, '$path.recovery');
    }
    final target = _target(asked.target, spec, path);
    if (spec.softTargets && !registry.isOneTarget(target)) {
      return GuideStep(
        id: said.id,
        kind: GuideStepKind.manual,
        destination: said.destination,
        text: said.text,
        optional: said.optional,
      );
    }
    return GuideStep(
      id: said.id,
      kind: said.kind,
      action: spec.id,
      expectedOutcomes: expected,
      text: said.text,
      optional: said.optional,
      target: target,
      label: registry.isLabel(asked.label) ? asked.label : null,
      destination: said.destination,
      anchor: _anchor(asked.anchor, spec, path),
      recovery: [
        for (final (i, advice) in asked.recovery.indexed)
          _step(advice, '$path.recovery[$i]', inRecovery: true),
      ],
    );
  }

  /// The outcomes [raw] the step waits for: only ones that answer [spec], and
  /// some exactly when it is a command.
  Set<String> _expected(List<Object?> raw, ActionSpec spec, String path) {
    final expected = <String>{};
    for (final o in raw) {
      if (o is! String || !spec.outcomes.contains(o)) {
        throw _Refusal(GuideIssueCode.inconsistent, '$path.expected_outcomes');
      }
      expected.add(o);
    }
    if (spec.isCommand != expected.isNotEmpty) {
      throw _Refusal(GuideIssueCode.inconsistent, '$path.expected_outcomes');
    }
    return expected;
  }

  /// The [target] as far as [spec] lists it. An unknown one is refused for a
  /// strict action; for a soft one it is left out, and the person then
  /// acknowledges the step.
  String? _target(String? target, ActionSpec spec, String path) {
    if (target == null || spec.targets.contains(target)) return target;
    if (spec.softTargets) return null;
    throw _Refusal(GuideIssueCode.inconsistent, '$path.target');
  }
}

/// What a step of a file says is to be done, still in the file's words.
class _Asked {
  const _Asked({
    required this.action,
    required this.expected,
    required this.recovery,
    required this.target,
    required this.label,
    required this.anchor,
  });

  final Object? action;
  final List<Object?> expected;
  final List<Object?> recovery;
  final String? target;
  final String? label;
  final Object? anchor;

  /// Whether nothing is asked, as on a step that is only read.
  bool get isNothing =>
      action == null &&
      expected.isEmpty &&
      recovery.isEmpty &&
      target == null &&
      label == null;
}

/// Ends the reading of a file at the first thing that is wrong.
class _Refusal implements Exception {
  const _Refusal(this.code, this.path);
  final GuideIssueCode code;
  final String path;
}
