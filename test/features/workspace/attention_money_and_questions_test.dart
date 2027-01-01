// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What needs you says of money which way it goes, and of a decision what is decided. A payment to confirm, a reminder to
// share, a payment to match and a service to charge stand under "Money that comes in"; an expense, a refund and the payment
// of a credit note under "Money that leaves". A decision is a question with the name and the amount in it, in every
// language and at 390 and 1280 px, and neither is said a second time under it. Whoever is asked about themselves is asked
// as such. A request that does not name what its question needs says its kind, never a sentence with a gap.
import 'package:deskilo/app/attention_sources/invoicing_todo_attention_source.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/application/receivables.dart' show ReminderMode, Tally;
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/attention_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/local_setup_views.dart' show eventTypeWord;
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

/// A request of Chiara's that waits for a decision; [by] is who recorded it.
WorkspaceEvent _request(EventType type, Map<String, dynamic> payload, {String by = 'chiara', String of = 'chiara'}) => WorkspaceEvent(
  id: '${type.name}-$of',
  workspaceId: 'ws-1',
  type: type,
  action: EventAction.submitted,
  actorMemberId: by,
  subjectMemberId: of,
  payload: payload,
  status: EventStatus.pending,
  createdAt: _now.subtract(const Duration(days: 1)),
);

final _payment = _request(EventType.payment, const {'amount_cents': 6000});
final _service = _request(EventType.serviceCharge, const {'amount_cents': 450, 'name': 'Coffee', 'quantity': 1});
final _expense = _request(EventType.expense, const {'amount_cents': 2450});
final _matched = _request(EventType.invoicePayment, const {'amount_cents': 12000, 'number': 'F-7'});
final _creditPaid = _request(EventType.invoicePayment, const {'amount_cents': 3000, 'number': 'G-2', 'resolution': 'refunded'}, of: 'dora');
final _refund = _request(EventType.refund, const {'amount_cents': 900});

/// A business where [waiting] wait for the decision of the reader, who is the member `me` and reads in [language].
List<Override> _business(List<WorkspaceEvent> waiting, {String language = 'en'}) => [
  ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), pinFormats: false),
  appFormatProvider.overrideWithValue(AppFormat(locale: language, currencyCode: 'EUR')),
  personalFormatProvider.overrideWithValue(AppFormat(locale: language, currencyCode: 'EUR')),
  enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
  myPermissionsProvider.overrideWithValue(const {}),
  myPendingEventsProvider.overrideWith((ref) async => waiting),
  memberNamesProvider.overrideWith((ref) async => const {'chiara': 'Chiara Bernard', 'dora': 'Dora Lenz', 'me': 'Florian Meyer'}),
  myMemberProvider.overrideWith(
    (ref) async => const Member(id: 'me', workspaceId: 'ws-1', userId: 'user-me', isAdmin: true, isOwner: true, status: MemberStatus.active),
  ),
  testReadyWorkspaceContext(),
];

/// Every text of the page of What needs you over [waiting], from the top.
Future<List<String>> _page(WidgetTester tester, List<WorkspaceEvent> waiting, {Size size = const Size(1280, 1400), String language = 'en'}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: _business(waiting, language: language),
      child: MaterialApp(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const AttentionScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return [for (final t in tester.widgetList<Text>(find.byType(Text))) ?t.data];
}

/// The names of the kinds of the lines the decisions [waiting] make, by the type each asks about.
Future<Map<String, String>> _kinds(List<WorkspaceEvent> waiting) async {
  final container = ProviderContainer(overrides: _business(waiting));
  addTearDown(container.dispose);
  final keep = container.listen(attentionProvider, (_, _) {});
  addTearDown(keep.close);
  return {
    for (final line in await container.read(attentionProvider.future))
      if (line.action == AttentionAction.decide) line.record!: line.kind.name,
  };
}

/// What the page says of [_payment], [_service], [_expense] and [_creditPaid] in each language, and its two headings.
const _said = {
  'en': (
    comesIn: 'Money that comes in · 2',
    leaves: 'Money that leaves · 2',
    questions: ['Has Chiara Bernard paid €60.00?', 'Charge Chiara Bernard €4.50 for Coffee?', 'Accept the expense of €24.50 from Chiara Bernard?', 'Pay €30.00 back to Dora Lenz?'],
  ),
  'fr': (
    comesIn: 'L’argent qui rentre · 2',
    leaves: 'L’argent qui sort · 2',
    questions: [
      'Est-ce que Chiara Bernard a payé 60,00 € ?',
      'Facturer 4,50 € à Chiara Bernard pour Coffee ?',
      'Accepter la dépense de 24,50 € présentée par Chiara Bernard ?',
      'Rembourser 30,00 € à Dora Lenz ?',
    ],
  ),
  'de': (
    comesIn: 'Geld, das hereinkommt · 2',
    leaves: 'Geld, das abfließt · 2',
    questions: ['Hat Chiara Bernard 60,00 € bezahlt?', 'Chiara Bernard 4,50 € für Coffee berechnen?', 'Die Ausgabe von Chiara Bernard über 24,50 € annehmen?', '30,00 € an Dora Lenz zurückzahlen?'],
  ),
  'es': (
    comesIn: 'Dinero que entra · 2',
    leaves: 'Dinero que sale · 2',
    questions: ['¿Chiara Bernard ha pagado 60,00 €?', '¿Cobrar 4,50 € a Chiara Bernard por Coffee?', '¿Aceptar el gasto de 24,50 € de Chiara Bernard?', '¿Devolver 30,00 € a Dora Lenz?'],
  ),
  'it': (
    comesIn: 'Denaro che entra · 2',
    leaves: 'Denaro che esce · 2',
    questions: ['Chiara Bernard ha pagato 60,00 €?', 'Addebitare 4,50 € a Chiara Bernard per Coffee?', 'Accettare la spesa di 24,50 € di Chiara Bernard?', 'Rimborsare 30,00 € a Dora Lenz?'],
  ),
};

/// [text] with every kind of space as a plain one: an amount is held together by spaces that do not break.
String _plain(String text) => text.replaceAll(RegExp('[\u00a0\u202f]'), ' ');

void main() {
  test('a decision about money stands with the way the money goes', () async {
    expect(await _kinds([_payment, _service, _matched, _expense, _creditPaid, _refund]), {
      _payment.id: 'moneyIn',
      _service.id: 'moneyIn',
      _matched.id: 'moneyIn',
      _expense.id: 'money',
      _creditPaid.id: 'money',
      _refund.id: 'money',
    }, reason: 'the refund of a credit note is recorded as its payment, and leaves all the same');
  });

  test('the invoicing work stands with the way its money goes, its paperwork with the month', () {
    const one = Tally(1, {'EUR': 1200});
    final kinds = {
      for (final kind in TodoKind.values)
        if (kind != TodoKind.invoiceTheMonth)
          for (final line in attentionOfTodos(
            [(kind: kind, tally: one, credits: one)],
            const [],
            mode: ReminderMode.byHand,
            holdsUnassigned: const {},
            monthRoute: '/invoices',
          ))
            kind: line.kind.name,
    };
    expect(kinds, {
      TodoKind.shareReminders: 'moneyIn',
      TodoKind.confirmPayments: 'moneyIn',
      TodoKind.matchPayments: 'moneyIn',
      TodoKind.payOutRefunds: 'money',
      TodoKind.notIssued: 'month',
      TodoKind.notThrough: 'month',
      TodoKind.rejectedEInvoices: 'month',
      TodoKind.issueDrafts: 'month',
      TodoKind.keepOriginals: 'month',
    });
  });

  for (final MapEntry(key: language, value: said) in _said.entries) {
    for (final width in [390.0, 1280.0]) {
      testWidgets('$language, ${width.toInt()} px: each decision is a question, under the heading of its money', (tester) async {
        final texts = [
          for (final t in await _page(tester, [_payment, _service, _expense, _creditPaid], size: Size(width, 1400), language: language)) _plain(t),
        ];
        expect(texts, containsAllInOrder([said.leaves, said.comesIn]));
        expect(texts, containsAll(said.questions));
        expect(texts.indexWhere((t) => t == said.questions[2]), inExclusiveRange(texts.indexOf(said.leaves), texts.indexOf(said.comesIn)));
        expect(texts.indexWhere((t) => t == said.questions[0]), greaterThan(texts.indexOf(said.comesIn)));
        for (final name in ['Chiara Bernard', 'Dora Lenz']) {
          expect(
            texts.where((t) => t.contains(name)),
            everyElement(isIn(said.questions)),
            reason: 'who and how much are in the question, and not a second time under it',
          );
        }
      });
    }
  }

  testWidgets('whoever is asked about a payment of their own is asked as such', (tester) async {
    final texts = await _page(tester, [_request(EventType.payment, const {'amount_cents': 6000}, of: 'me')]);
    expect(texts, contains('Have you paid €60.00?'));
    expect(texts.join('\n'), isNot(contains('Florian Meyer paid')));
  });

  testWidgets('a request without its amount says its kind and who it is about, with no gap', (tester) async {
    final texts = await _page(tester, [_request(EventType.payment, const {})]);
    expect(texts, contains('Decide: Payment'));
    expect(texts.join('\n'), contains('Chiara Bernard'));
  });

  testWidgets('a request about somebody the names no longer hold says its kind, and asks nothing about an unknown person', (tester) async {
    final texts = await _page(tester, [_request(EventType.memberAbsence, const {}, of: 'gone')]);
    final en = lookupAppLocalizations(const Locale('en'));
    expect(texts, contains(en.attentionDecide(eventTypeWord(en, EventType.memberAbsence.dbName))));
    expect(texts.join(), isNot(contains(en.eventPersonUnknown)));
  });
}
