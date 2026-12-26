// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3703 (configuration C2, ADR 0054) -- every answer and level of the setup journey says where it came from.
//   * A journey saved before sources existed reads with every answer and level earlier.
//   * The sources, the undecided questions and the catalogue version round-trip; a record is never stored as said.
//   * Opening without a saved journey, an answer the levels already stand for is assumed; with one, its sources hold.
//   * A save marks the levels the owner chose as theirs, the others as recommended.
//   * A save that names no sources keeps the stored ones; the Demo shows an earlier journey and an assumed answer.
//   * The questionnaire says where an answer came from until the owner confirms it.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_opening.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_question_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// The same answers from the same sources as [other].
Matcher _opensLike(SetupOpening other) => isA<SetupOpening>()
    .having((o) => o.answers, 'answers', other.answers)
    .having((o) => o.sources, 'sources', other.sources);

void main() {
  test(
    'a journey from before sources reads every answer and level as earlier',
    () {
      final j = SetupJourney.fromJson({
        'answers': {'issue_invoices': true},
        'levels': {'money': 'invoices'},
        'version': 3,
      })!;
      expect(
        j.provenance.answerSource('issue_invoices'),
        SetupAnswerSource.earlier,
      );
      expect(
        j.provenance.answerSource('pay_online'),
        SetupAnswerSource.earlier,
      );
      expect(
        j.provenance.levelSource(SetupProcess.money),
        SetupLevelSource.earlier,
      );
      expect(j.provenance.catalogueVersion, isNull);
    },
  );

  test('sources, undecided answers and the catalogue round-trip; a record is never stored', () {
    final j = SetupJourney.fromJson({
      'answers': {'issue_invoices': true, 'pay_online': false},
      'levels': {'money': 'invoices'},
      'answer_sources': {
        'issue_invoices': 'owner',
        'vat_registered': 'inferred',
        'unknown_q': 'someday',
      },
      'level_sources': {'money': 'recommendation'},
      'undecided_answers': ['pay_online'],
      'catalogue_version': 1,
      'version': 4,
    })!;
    final p = j.provenance;
    expect(p.answerSource('issue_invoices'), SetupAnswerSource.owner);
    expect(p.answerSource('vat_registered'), SetupAnswerSource.inferred);
    expect(p.answerSource('pay_online'), SetupAnswerSource.undecided);
    expect(
      p.answerSources.containsKey('unknown_q'),
      isFalse,
      reason: 'a source this app does not know is left out',
    );
    expect(p.levelSource(SetupProcess.money), SetupLevelSource.recommendation);
    expect(p.catalogueVersion, 1);
    const withRecord = SetupProvenance(
      answerSources: {
        'vat_registered': SetupAnswerSource.record,
        'issue_invoices': SetupAnswerSource.owner,
      },
    );
    expect(withRecord.storedAnswerSources, {'issue_invoices': 'owner'});
  });

  test('opening without a saved journey, what the business already does is assumed; with one, its sources hold', () {
    const stored = {WorkspaceFeature.invoicing};
    final assumed = setupOpeningOf(saved: null, stored: stored, kinds: null).sources;
    expect(assumed['issue_invoices'], SetupAnswerSource.inferred);
    expect(
      assumed.containsKey('association'),
      isFalse,
      reason: 'a question with no evidence is asked, not assumed',
    );
    final saved = SetupJourney.fromJson({
      'answers': {'issue_invoices': true, 'association': true},
      'levels': <String, Object?>{},
      'answer_sources': {'issue_invoices': 'owner'},
      'version': 1,
    });
    final kept = setupOpeningOf(saved: saved, stored: stored, kinds: null);
    expect(kept.sources['issue_invoices'], SetupAnswerSource.owner);
    expect(kept.sources['association'], SetupAnswerSource.earlier);
    expect(kept.answers['association'], isTrue, reason: 'no feature says it: the saved answer holds');
  });

  test('a journey an assistant left without answers: each question is still open, with the usual answer of the kind', () {
    // what the setup through an assistant stores where nobody had set the business up: the levels, and no answer
    final levelsOnly = SetupJourney.fromJson({
      'answers': <String, Object?>{},
      'levels': <String, Object?>{},
      'level_sources': <String, Object?>{},
      'version': 1,
    });
    for (final kind in KnownBusinessKind.values) {
      final opening = setupOpeningOf(saved: levelsOnly, stored: const {}, kinds: {kind});
      expect(opening, _opensLike(setupOpeningOf(saved: null, stored: const {}, kinds: {kind})), reason: kind.code);
    }
    final studio = setupOpeningOf(saved: levelsOnly, stored: const {}, kinds: {KnownBusinessKind.studio});
    expect(studio.answers['vat_registered'], isTrue);
    expect(studio.sources['vat_registered'], SetupAnswerSource.kind, reason: 'a proposal, marked as one');
  });

  test('in a journey with some answers, only the questions without one are open', () {
    final some = SetupJourney.fromJson({
      'answers': {'association': false},
      'levels': <String, Object?>{},
      'answer_sources': {'association': 'owner'},
      'version': 2,
    });
    final opening = setupOpeningOf(saved: some, stored: const {}, kinds: {KnownBusinessKind.association, KnownBusinessKind.studio});
    expect(opening.answers['association'], isFalse, reason: 'somebody said no');
    expect(opening.sources['association'], SetupAnswerSource.owner);
    expect(opening.sources['vat_registered'], SetupAnswerSource.kind);
    expect(opening.sources, isNot(contains('pay_online')), reason: 'nobody said no');
  });

  test('a feature switched off since the answer opens with no, and says it is read from the business', () {
    final saved = SetupJourney.fromJson({
      'answers': {'pay_online': true},
      'levels': <String, Object?>{},
      'answer_sources': {'pay_online': 'owner'},
      'version': 1,
    });
    final off = setupOpeningOf(saved: saved, stored: const {}, kinds: null);
    expect(off.answers['pay_online'], isFalse);
    expect(off.sources['pay_online'], SetupAnswerSource.inferred);
    final on = setupOpeningOf(saved: saved, stored: {WorkspaceFeature.onlinePayments}, kinds: null);
    expect(on.answers['pay_online'], isTrue);
    expect(on.sources['pay_online'], SetupAnswerSource.owner);
  });

  test('a studio that never answered opens its VAT question with the usual yes and says so; a record comes first', () {
    const studio = {KnownBusinessKind.studio};
    final usual = setupOpeningOf(saved: null, stored: const {}, kinds: studio);
    expect(usual.answers['vat_registered'], isTrue);
    expect(usual.sources['vat_registered'], SetupAnswerSource.kind);
    final record = setupOpeningOf(saved: null, stored: const {}, kinds: studio, vatRegistered: false);
    expect(record.answers['vat_registered'], isFalse);
    expect(record.sources['vat_registered'], SetupAnswerSource.record);
    final practice = setupOpeningOf(saved: null, stored: const {}, kinds: {KnownBusinessKind.practice});
    expect(practice.answers['vat_registered'], isFalse, reason: 'not usual for a practice');
    expect(practice.sources, isNot(contains('vat_registered')));
    final answered = SetupJourney.fromJson({
      'answers': {'vat_registered': false},
      'levels': <String, Object?>{},
      'version': 1,
    });
    expect(setupOpeningOf(saved: answered, stored: const {}, kinds: studio).answers['vat_registered'], isFalse);
  });

  test('a save marks the levels the owner chose as theirs, the others as recommended', () {
    final p = setupProvenanceToSave(
      {'issue_invoices': SetupAnswerSource.owner},
      {'pay_online'},
      [SetupProcess.money],
    );
    expect(p.levelSource(SetupProcess.money), SetupLevelSource.owner);
    expect(p.levelSource(SetupProcess.tax), SetupLevelSource.recommendation);
    expect(p.undecided, {'pay_online'});
    expect(p.catalogueVersion, setupCatalogueVersion);
  });

  test('a save naming no sources keeps the stored ones; the Demo shows an earlier journey and an assumed answer', () async {
    final repo = FakeLocalSetupRepository()
      ..seedDemoJourneys(earlier: 'ws-2', head: 'ws-1');
    final earlier = (await repo.setupJourney('ws-2'))!;
    expect(
      earlier.provenance.answerSource('issue_invoices'),
      SetupAnswerSource.earlier,
    );
    final head = (await repo.setupJourney('ws-1'))!;
    expect(
      head.provenance.answerSource('issue_invoices'),
      SetupAnswerSource.owner,
    );
    expect(
      head.provenance.answerSource('pay_online'),
      SetupAnswerSource.inferred,
    );
    await repo.saveSetupJourney(
      'ws-1',
      answers: head.answers,
      levels: head.levels,
      expectedVersion: head.version,
      requestId: 'r-1',
    );
    expect(
      (await repo.setupJourney('ws-1'))!.provenance.answerSource('pay_online'),
      SetupAnswerSource.inferred,
    );
  });

  testWidgets(
    'the questionnaire says where an answer came from until the owner confirms it',
    (tester) async {
      await pumpApp(
        tester,
        Material(
          child: SingleChildScrollView(
            child: SetupQuestionGroup(
              id: SetupQuestionArea.money,
              title: 'Money',
              questions: const ['issue_invoices', 'pay_online'],
              answers: const SetupAnswers({'issue_invoices', 'pay_online'}),
              unknown: const {},
              busy: false,
              open: true,
              controller: ExpansibleController(),
              focusOf: (_) => FocusNode(),
              onAnswer: (_, {required yes, unknown = false}) {},
              sources: const {
                'issue_invoices': SetupAnswerSource.owner,
                'pay_online': SetupAnswerSource.inferred,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('setup-question-pay_online-source')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('setup-question-issue_invoices-source')),
        findsNothing,
        reason: 'what the owner said needs no note',
      );
    },
  );

  group('#3703 part 2', () {
    test('a file says where each answer came from; nothing proves its business, so the import offers them again', () {
      const xml = """<?xml version="1.0" encoding="UTF-8"?>
<deskilo-workspace version="2"><setup><profile catalogue="1">
  <answer question="issue_invoices" value="true" source="owner"/>
  <answer question="pay_online" value="true" source="inferred"/>
  <answer question="vat_registered" value="true" source="record"/>
  <answer question="keep_books" value="undecided"/>
  <level of="money" value="invoices"/>
</profile></setup></deskilo-workspace>""";
      final profile = SetupProfile.fromWorkspaceXml(xml)!;
      final p = profile.provenance;
      expect(p.answerSource('issue_invoices'), SetupAnswerSource.owner);
      expect(p.answerSource('keep_books'), SetupAnswerSource.undecided);
      expect(
        profile.answers['keep_books'],
        isFalse,
        reason: 'undecided is no answer',
      );
      expect(p.catalogueVersion, 1);
      final imported = p.asImported;
      expect(
        imported.answerSource('issue_invoices'),
        SetupAnswerSource.earlier,
        reason: "an owner's choice is offered again",
      );
      expect(
        imported.answerSource('pay_online'),
        SetupAnswerSource.inferred,
        reason: 'an assumption is never promoted',
      );
      expect(imported.answerSource('keep_books'), SetupAnswerSource.undecided);
      expect(
        imported.answerSources.containsKey('vat_registered'),
        isFalse,
        reason: "a record is read here, not taken from a file",
      );
      expect(
        imported.levelSource(SetupProcess.money),
        SetupLevelSource.earlier,
      );
    });

    test('a confirmed VAT regime answers from the record; an unconfirmed one stays asked', () {
      expect(
        vatRegisteredOnRecord('vat_registered', null),
        isNull,
        reason: 'a default value is no confirmation',
      );
      expect(
        vatRegisteredOnRecord('not_subject', DateTime.utc(2026, 12, 9)),
        isFalse,
        reason: 'confirming the default value is a confirmed no',
      );
      expect(
        vatRegisteredOnRecord('vat_registered', DateTime.utc(2026, 12, 9)),
        isTrue,
      );
      final saved = SetupJourney.fromJson({
        'answers': {'vat_registered': true},
        'levels': <String, Object?>{},
        'answer_sources': {'vat_registered': 'owner'},
        'version': 1,
      });
      final record = setupOpeningOf(saved: saved, stored: const {}, kinds: null, vatRegistered: false);
      expect(record.answers['vat_registered'], isFalse, reason: 'the record is the current fact');
      expect(record.sources['vat_registered'], SetupAnswerSource.record);
      final said = setupOpeningOf(saved: saved, stored: const {}, kinds: null);
      expect(said.sources['vat_registered'], SetupAnswerSource.owner);
    });
  });
}
