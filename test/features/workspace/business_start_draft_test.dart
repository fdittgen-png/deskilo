// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is asked about a business before it exists, and the screens that ask it: each kind its own questions, no floor
// plan for who has no places, the answers given by hand kept as long as they are asked.
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_question.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_screens.dart';
import 'package:flutter_test/flutter_test.dart';

const StartPlace _france = (country: 'FR', hasVat: true);

/// A country whose till this app has no rules for, and that has no VAT.
const StartPlace _states = (country: 'US', hasVat: false);

BusinessStartDraft _of(KnownBusinessKind kind, [Set<KnownBusinessKind> more = const {}]) =>
    BusinessStartDraft(kind: kind, moreKinds: more);

/// The questions of [draft] in [place], as "topic: ids".
Map<String, List<String>> _asked(BusinessStartDraft draft, [StartPlace place = _france]) => {
  for (final MapEntry(:key, :value) in draft.questionsIn(place).entries) key.name: [for (final q in value) q.id],
};

List<String> _screens(BusinessStartDraft draft, {StartPlace place = _france, bool hosted = false}) => [
  for (final s in onboardingScreensOf(draft, place, hosted: hosted)) s.name,
];

const _buyers = ['issue_invoices', 'members_owe_money', 'sells_at_counter'];

void main() {
  test('each kind is asked its own questions, six at the most', () {
    expect(
      {for (final kind in KnownBusinessKind.values) kind: _asked(_of(kind))},
      {
        KnownBusinessKind.coworking: {
          'sessions': ['gives_sessions'],
          'buyers': _buyers,
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.studio: {
          'places': ['books_places'],
          'buyers': _buyers,
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.practice: {
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.salon: {
          'buyers': ['issue_invoices', 'sells_at_counter'],
          'stock': ['keeps_stock'],
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.freelancer: {
          'sessions': ['gives_sessions'],
          'orders': ['makes_quotes', 'takes_orders', 'runs_projects'],
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.shop: {
          'buyers': ['issue_invoices', 'sells_at_counter'],
          'orders': ['makes_quotes', 'takes_orders'],
          'stock': ['keeps_stock'],
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.service: {
          'sessions': ['gives_sessions'],
          'orders': ['makes_quotes', 'takes_orders', 'runs_projects'],
          'stock': ['keeps_stock'],
          'vat': ['vat_registered'],
        },
        KnownBusinessKind.association: {
          'sessions': ['gives_sessions'],
          'buyers': _buyers,
          'vat': ['vat_registered'],
        },
      },
    );
  });

  test('a country without a till or without VAT is not asked about them, and a list of one box is no question', () {
    expect(_asked(_of(KnownBusinessKind.salon), _states), {
      'stock': ['keeps_stock'],
    });
    expect(_asked(_of(KnownBusinessKind.coworking), _states)['buyers'], ['issue_invoices', 'members_owe_money']);
    expect(_of(KnownBusinessKind.salon).answersIn(_states).yes, isNot(contains('vat_registered')));
    expect(_of(KnownBusinessKind.salon).answersIn(_states).yes, contains('issue_invoices'));
  });

  test('a further kind adds its questions, and what one kind decides is not asked of the other', () {
    final both = _of(KnownBusinessKind.studio, {KnownBusinessKind.coworking});
    expect(_asked(both).keys, ['buyers', 'vat']);
    expect(both.answersIn(_france).yes, containsAll(['books_places', 'gives_sessions']));
    expect(_asked(_of(KnownBusinessKind.salon, {KnownBusinessKind.shop})).keys, ['buyers', 'orders', 'stock', 'vat']);
  });

  test('a question the page asks is one the setup asks the same kind later', () {
    for (final q in setupQuestionTable) {
      expect(q.askedOf, containsAll(q.firstAskedOf), reason: q.id);
      expect(q.usualYes, containsAll(q.decidedYesFor), reason: q.id);
      expect(q.firstAskedOf.intersection(q.decidedYesFor), isEmpty, reason: q.id);
    }
  });

  test('another kind keeps an answer given by hand that it asks too, and puts the others back', () {
    final studio = _of(KnownBusinessKind.studio)
        .withAnswer('books_places', yes: true)
        .withAnswer('vat_registered', yes: false);
    final salon = studio.withKind(KnownBusinessKind.salon);
    expect(salon.given, {'vat_registered': false});
    expect(salon.answersIn(_france)['books_places'], isFalse);
    expect(salon.withKind(KnownBusinessKind.studio).answersIn(_france)['books_places'], isFalse);
  });

  test('the screens follow the kind and its answers', () {
    expect(_screens(_of(KnownBusinessKind.freelancer)), ['name', 'where', 'kind', 'work', 'confirm']);
    expect(_screens(_of(KnownBusinessKind.studio)), ['name', 'where', 'kind', 'work', 'confirm']);
    expect(_screens(_of(KnownBusinessKind.studio).withAnswer('books_places', yes: true)), [
      'name', 'where', 'kind', 'work', 'plan', 'confirm', //
    ]);
    expect(_screens(_of(KnownBusinessKind.coworking)), ['name', 'where', 'kind', 'work', 'plan', 'confirm']);
    expect(_screens(_of(KnownBusinessKind.practice), place: _states), ['name', 'where', 'kind', 'confirm']);
    expect(_screens(const BusinessStartDraft(), hosted: true), ['name', 'where', 'confirm']);
    expect(onboardingScreensCounted(const BusinessStartDraft(), hosted: false), isFalse);
    expect(onboardingScreensCounted(_of(KnownBusinessKind.shop), hosted: false), isTrue);
  });

  test('a kept draft comes back with every answer, one of the first version with its name and place', () {
    final now = DateTime.utc(2026, 12, 24);
    final start = _of(KnownBusinessKind.shop, {KnownBusinessKind.service})
        .withShopType(ShopType.values.first.wire)
        .withAnswer('keeps_stock', yes: false);
    final intent = CreationIntent(
      requestId: 'r-1',
      name: 'Epicerie',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      shape: CreationShape.real,
      templateId: null,
      start: start,
    );
    final raw = CreationDraft(userId: 'u', savedAt: now, intent: intent).encode();
    final back = CreationDraft.decodeFor(raw, userId: 'u', now: now)!.intent;
    expect(back.start, start);
    expect(back.sameMaterial(intent), isTrue);

    const first =
        '{"v":1,"userId":"u","savedAt":"2026-12-23T00:00:00.000Z","intent":{"requestId":"r-1","name":"Epicerie",'
        '"countryCode":"FR","currencyCode":"EUR","timezone":"Europe/Paris","shape":"test","templateId":"tpl"}}';
    final old = CreationDraft.decodeFor(first, userId: 'u', now: now)!.intent;
    expect((old.name, old.countryCode, old.start.kind), ('Epicerie', 'FR', null));
    expect(CreationDraft.decodeFor(first.replaceFirst('"v":1', '"v":3'), userId: 'u', now: now), isNull);
  });
}
