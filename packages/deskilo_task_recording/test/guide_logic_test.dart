// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a guide is made, read, linked and edited for a host that is not
// Deskilo: a workshop with two pages and names of its own. The actions and
// the pages are handed in; the package knows neither.

import 'dart:convert';

import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:test/test.dart';

/// The workshop's actions. The generic ones have names the package never saw.
const _workshop = ActionRegistry(
  contractVersion: 1,
  surfaces: [
    RecorderSurface('shop.any'),
    RecorderSurface('shop.bench', page: '/bench'),
  ],
  actions: [
    ActionSpec(
      'shop.go',
      surface: 'shop.any',
      kind: ActionKind.navigate,
      generic: GenericAction.openScreen,
      targets: {'/bench', '/store'},
      payloadFields: {'drawer'},
      softTargets: true,
    ),
    ActionSpec(
      'shop.press',
      surface: 'shop.any',
      kind: ActionKind.select,
      generic: GenericAction.tap,
      targets: {'saw', 'drill', 'row{}', 'nameless'},
      payloadFields: {'label'},
      softTargets: true,
    ),
    ActionSpec(
      'shop.window',
      surface: 'shop.any',
      kind: ActionKind.open,
      generic: GenericAction.openWindow,
    ),
    ActionSpec(
      'shop.type',
      surface: 'shop.any',
      kind: ActionKind.fieldCommit,
      generic: GenericAction.commitField,
      targets: {'length'},
    ),
    ActionSpec(
      'bench.cut',
      surface: 'shop.bench',
      kind: ActionKind.submit,
      outcomes: {'cut.done', 'cut.refused'},
    ),
    ActionSpec(
      'bench.sort',
      surface: 'shop.bench',
      kind: ActionKind.submit,
      outcomes: {'cut.done', 'cut.refused'},
      replacesPress: true,
    ),
  ],
  outcomes: [
    OutcomeSpec('cut.done', state: ObservationState.confirmed),
    OutcomeSpec('cut.refused', state: ObservationState.refused),
  ],
  prerequisites: [],
  safeFields: {
    'label': SafeField('label', {'sawTitle'}, soft: true),
    'drawer': SafeField('drawer', {'left'}),
  },
  acceptsPage: _isPage,
  unnamedControl: 'nameless',
);

const _pageNames = {'/bench', '/store', '/store?drawer=left', '/order/:id'};

bool _isPage(String page) => _pageNames.contains(page);

/// The workshop's pages: the store is one route with drawers.
class _Pages implements PageCatalogue {
  const _Pages();

  @override
  bool holds(String page) => _isPage(page);

  @override
  String? pageOf(String? pattern) =>
      pattern != null && holds(pattern) ? pattern : null;

  @override
  String? pageOpened(String? target, Map<String, String> payload) =>
      target == '/store' && payload['drawer'] == 'left'
      ? '/store?drawer=left'
      : pageOf(target);

  @override
  String? pageOfSurface(String? id) => _workshop.surface(id)?.page;

  @override
  String? pageOfAction(String? id) =>
      pageOfSurface(_workshop.action(id)?.surface);

  @override
  String? entryOf(String page) => page == '/order/:id' ? '/store' : page;
}

const _pages = _Pages();

/// What the workshop recorded, one row for each thing that happened.
TaskRecording _recording(List<Map<String, Object?>> rows) => TaskRecording(
  actionContractVersion: 1,
  platform: RecordingPlatform.linux,
  segments: const [RecordingSegment(index: 0, startMs: 0)],
  steps: [
    for (final (i, row) in rows.indexed)
      RecordedStep(
        seq: i + 1,
        segment: 0,
        elapsedMs: i,
        kind: row['kind'] as StepKind? ?? StepKind.action,
        surface: row['surface'] as String? ?? 'shop.any',
        action: row['action'] as String?,
        actionVersion: 1,
        target: row['target'] as String?,
        op: row['op'] as String?,
        state: row['op'] != null && row['outcome'] == null
            ? ObservationState.attempted
            : null,
        outcome: row['outcome'] as String?,
        payload: SafePayload.minimize(
          const {'label', 'drawer'},
          (row['payload'] as Map<String, Object?>?) ?? const {},
          fields: _workshop.safeFields,
        ),
      ),
  ],
);

TaskGuide _compiled(List<Map<String, Object?>> rows) =>
    compileGuide(_recording(rows), registry: _workshop, pages: _pages);

GuideDecodeResult _read(String text, {GuideRefusalObserver? onRefused}) =>
    decodeGuideText(
      text,
      registry: _workshop,
      pages: _pages,
      onRefused: onRefused,
    );

void main() {
  test('a recording becomes a guide by the names and pages of the host', () {
    final guide = _compiled([
      {
        'action': 'shop.go',
        'target': '/store',
        'payload': {'drawer': 'left'},
      },
      {
        'action': 'shop.press',
        'target': 'saw',
        'payload': {'label': 'sawTitle'},
      },
      {'action': 'shop.window'},
      {'action': 'bench.cut', 'surface': 'shop.bench', 'op': 'a'},
      {
        'kind': StepKind.observation,
        'surface': 'shop.bench',
        'op': 'a',
        'outcome': 'cut.done',
      },
    ]);
    final [open, tap, cut] = guide.steps;
    expect(open.destination, '/store?drawer=left');
    expect((tap.target, tap.label), ('saw', 'sawTitle'));
    expect(tap.destination, '/store?drawer=left');
    expect(cut.expectedOutcomes, {'cut.done'});
    expect(cut.anchor, 'saw');
    expect(cut.destination, '/bench');
    expect(cut.recovery.single.isAdvice, isTrue);
  });

  test('a command reported in place of its press has no button before it', () {
    Map<String, Object?> sort(String op) => {
      'action': 'bench.sort',
      'surface': 'shop.bench',
      'op': op,
    };
    const saw = {'action': 'shop.press', 'target': 'saw'};
    final [_, sorted] = _compiled([saw, sort('a')]).steps;
    expect((sorted.action, sorted.anchor), ('bench.sort', null));
    // Refused and repeated: what was pressed before it has not led to it.
    final again = _compiled([
      saw,
      sort('a'),
      {
        'kind': StepKind.observation,
        'surface': 'shop.bench',
        'op': 'a',
        'outcome': 'cut.refused',
      },
      sort('b'),
    ]);
    expect(again.steps.map((s) => s.action), ['shop.press', 'bench.sort']);
  });

  test('a command sent from a field has no button', () {
    final guide = _compiled([
      {'action': 'shop.press', 'target': 'saw'},
      {'action': 'shop.type', 'target': 'length'},
      {'action': 'bench.cut', 'surface': 'shop.bench', 'op': 'a'},
    ]);
    expect(guide.steps.last.action, 'bench.cut');
    expect(guide.steps.last.anchor, isNull);
  });

  test('a control without one name becomes a step for the reader alone', () {
    for (final target in ['nameless', 'row{}', null]) {
      final guide = _compiled([
        {'action': 'shop.press', 'target': target},
      ]);
      expect(guide.steps.single.kind, GuideStepKind.manual, reason: '$target');
    }
  });

  test('a file reads back as it was written', () {
    final text = encodeGuideText(
      _compiled([
        {'action': 'shop.go', 'target': '/bench'},
        {'action': 'shop.press', 'target': 'drill'},
        {'action': 'bench.cut', 'surface': 'shop.bench', 'op': 'a'},
      ]),
    );
    final back = _read(text);
    expect(back.runnable, isTrue);
    expect(encodeGuideText(back.guide!), text);
    expect(back.guide!.steps.last.anchor, 'drill');
  });

  test('a refused file is told to the host, with its fault and no words', () {
    final told = <GuideIssue>[];
    void note(GuideIssue issue, Object error, StackTrace stackTrace) =>
        told.add(issue);

    expect(_read('no guide', onRefused: note).accepted, isFalse);
    final elsewhere = jsonEncode({
      'format': taskGuideFormat,
      'schema_version': 3,
      'action_contract_version': 1,
      'steps': [
        {'id': 'g1', 'kind': 'instruction', 'destination': '/attic'},
      ],
    });
    expect(_read(elsewhere, onRefused: note).accepted, isFalse);
    expect(told.map((i) => i.code), [
      GuideIssueCode.notJson,
      GuideIssueCode.badValue,
    ]);
    expect(told.last.path, r'steps[0].destination');
    expect(_read(elsewhere).accepted, isFalse, reason: 'nobody has to listen');
  });

  test('advice in the place of a step, and a step as advice, are refused', () {
    String file(String id, String adviceId) => jsonEncode({
      'format': taskGuideFormat,
      'schema_version': 3,
      'action_contract_version': 1,
      'steps': [
        {
          'id': id,
          'kind': 'perform',
          'action': 'bench.cut',
          'expected_outcomes': ['cut.done'],
          'recovery': [
            {'id': adviceId, 'kind': 'instruction'},
          ],
        },
      ],
    });
    expect(_read(file('g1', 'g1r1')).accepted, isTrue);
    for (final (id, adviceId, path) in [
      ('g1r1', 'g1r2', 'steps[0].id'),
      ('g1', 'g2', 'steps[0].recovery[0].id'),
      ('g1', 'g1r0', 'steps[0].recovery[0].id'),
      ('x1', 'g1r1', 'steps[0].id'),
    ]) {
      final refused = _read(file(id, adviceId));
      expect(refused.accepted, isFalse);
      expect(refused.issues.single.path, path);
    }
  });

  test('the control of a step: its action\'s, its target\'s, its anchor', () {
    final registry = ActionRegistry(
      contractVersion: 1,
      surfaces: const [RecorderSurface('shop.any')],
      actions: [
        const ActionSpec(
          'fixed',
          surface: 'shop.any',
          kind: ActionKind.select,
          control: 'lever',
        ),
        ActionSpec(
          'chosen',
          surface: 'shop.any',
          kind: ActionKind.select,
          controlOf: (target) => target == 'saw' ? 'saw-button' : null,
        ),
      ],
      outcomes: const [],
      prerequisites: const [],
      safeFields: const {},
      acceptsPage: _isPage,
    );
    String? control(String? action, {String? target}) => guideStepControl(
      GuideStep(
        id: 'g1',
        kind: GuideStepKind.perform,
        action: action,
        target: target,
        anchor: 'anchor',
      ),
      registry: registry,
    );
    expect(control('fixed', target: 'saw'), 'lever');
    expect(control('chosen', target: 'saw'), 'saw-button');
    expect(control('chosen', target: 'drill'), 'anchor');
    expect(control('chosen'), 'anchor');
    expect(control(null), 'anchor');
  });

  group('pages and edits', () {
    const go = GuideStep(
      id: 'g1',
      kind: GuideStepKind.perform,
      action: 'shop.go',
      target: '/store',
    );
    const press = GuideStep(
      id: 'g2',
      kind: GuideStepKind.perform,
      action: 'shop.press',
      target: 'saw',
    );

    test('a step without a page is on the page opened before it', () {
      expect(
        guideStepRoute([go, press], press, registry: _workshop, pages: _pages),
        '/store',
      );
      final linked = linkedGuide(
        TaskGuide(actionContractVersion: 1, steps: const [go, press]),
        registry: _workshop,
        pages: _pages,
      );
      expect(linked!.steps.map((s) => s.destination), ['/store', '/store']);
      expect(
        linkedGuide(
          TaskGuide(actionContractVersion: 1, steps: const [press]),
          registry: _workshop,
          pages: _pages,
        ),
        isNull,
      );
    });

    test('taking a step away leaves the others on their page', () {
      final left = withoutStep(
        [go, press],
        'g1',
        registry: _workshop,
        pages: _pages,
      );
      expect(left.single.destination, '/store');
      final noted = withNote(
        [go, press],
        1,
        'Mind your fingers.',
        registry: _workshop,
        pages: _pages,
      );
      expect((noted.last.id, noted.last.destination), ('g3', '/store'));
    });

    test('a tap without a name never carries the run ahead', () {
      GuideRun run(GuideStep later) => GuideRun(
        TaskGuide(
          actionContractVersion: 1,
          steps: [
            const GuideStep(
              id: 'g0',
              kind: GuideStepKind.instruction,
              optional: true,
            ),
            later,
          ],
        ),
        registry: _workshop,
      );
      final named = run(press)..onAction('shop.press', target: 'saw');
      expect(named.statusOf('g2'), GuideStepStatus.done);
      for (final target in ['nameless', null]) {
        final step = GuideStep(
          id: 'g2',
          kind: GuideStepKind.perform,
          action: 'shop.press',
          target: target,
        );
        final waiting = run(step)..onAction('shop.press', target: 'nameless');
        expect(waiting.statusOf('g2'), GuideStepStatus.pending);
      }
    });
  });
}
