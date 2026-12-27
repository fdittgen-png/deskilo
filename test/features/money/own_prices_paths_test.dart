// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member's own prices on every way a person meets them: the page in Me, the document the member fetches, the one the
// business sends and the one the designer shows. All say the same, and none is made from a deal that did not answer.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/domain/own_price_groups.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/presentation/widgets/template_live_data.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/own_prices_provider.dart';
import 'package:deskilo/features/workspace/presentation/member_admin/member_terms_actions.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/money_faces.dart' show face, pumpFaces;

final _deal = PriceNegotiation(
  defaultFeeCents: 25000,
  defaultOverageFeeCents: 1200,
  active: NegotiationDeal(feeCents: 15000, overageFeeCents: 700, discountPercent: 10, validFrom: DateTime(2026, 5), status: 'active'),
);

final _card = find.byKey(const ValueKey('negotiation-card'));

/// The deals of every member: [_deal] once [answers], a server that is away before.
Override _dealsOnce(bool Function() answers) => priceNegotiationProvider.overrideWith((ref, memberId) async {
      if (!answers()) throw StateError('offline');
      return _deal;
    });

/// [text] without its spaces and capitals: a page breaks its lines and prints a heading in capitals.
String _bare(String text) => text.replaceAll(RegExp(r'\s'), '').toLowerCase();

/// Every word and amount of [groups] a page has to show.
Iterable<String> _saidBy(OwnPriceGroups groups) => [
      groups.title,
      groups.from,
      groups.basis,
      groups.discount,
      for (final row in [...groups.monthly, ...groups.onUse, ...groups.included]) ...[row.label, row.when, row.amount],
    ].where((text) => text.isNotEmpty);

/// Starts the sending of the first member's agreement by the business.
Future<void> _send(BuildContext context, WidgetRef ref) async {
  final member = (await ref.read(workspaceMembersProvider.future)).first;
  if (context.mounted) await sendMemberAgreement(context, ref, member, 'Ana Martin');
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the three groups stand in Me at ${width.toInt()} px, and every price in one line', (tester) async {
      final money = DemoMoney()..negotiations['member-1'] = _deal;
      await pumpFaces(tester, money: money, size: Size(width, 900));
      await face(tester, MoneyFace.documents);
      await tester.ensureVisible(_card);
      await tester.pumpAndSettle();
      var above = tester.getRect(_card).top;
      for (final group in ['monthly', 'use', 'included']) {
        final place = tester.getRect(find.byKey(ValueKey('own-prices-$group')));
        expect(place.top, greaterThan(above));
        expect(place.left, greaterThanOrEqualTo(0));
        expect(place.right, lessThanOrEqualTo(width));
        above = place.top;
      }
      expect(tester.getSize(find.text('€150.00').first).height, lessThan(30));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a deal that cannot be read: the page says so, shows no price, and has them after Try again', (tester) async {
    var answering = false;
    await pumpFaces(tester, extraOverrides: [_dealsOnce(() => answering)], retry: (_, _) => null);
    await face(tester, MoneyFace.documents);
    expect(_card, findsNothing);
    expect(find.byKey(const ValueKey('own-price-fee')), findsNothing);
    final again = find.byKey(const ValueKey('inline-banner-action'));
    await tester.ensureVisible(again.first);
    answering = true;
    await tester.tap(again.first);
    await tester.pumpAndSettle();
    expect(find.descendant(of: _card, matching: find.text('€150.00')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the document the member opens says what the page in Me says', (tester) async {
    final money = DemoMoney()..negotiations['member-1'] = _deal;
    await pumpFaces(tester, money: money);
    await face(tester, MoneyFace.documents);
    final context = tester.element(_card);
    final facts = ProviderScope.containerOf(context).read(agreementFactsProvider('member-1')).requireValue;
    final german = ownPriceGroups(reportStringsFor(context, l10n: AppLocalizationsDe(), localeName: 'de'), facts);
    final document = find.byKey(const ValueKey('agreement-report-button'));
    await tester.ensureVisible(document);
    await tester.tap(document);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-doc-quick')));
    await tester.pumpAndSettle();
    final shown = _bare(tester
        .widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('report-quick-preview')), matching: find.byType(Text)))
        .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
        .join());
    expect(german.title, 'Vereinbarung');
    for (final said in _saidBy(german)) {
      expect(shown, contains(_bare(said)));
    }
  });

  testWidgets('the file the business sends and the designer say the same of a member', (tester) async {
    final (:context, :ref, :shared) = await pumpLetterBusiness(tester, overrides: [
      priceNegotiationsOnProvider.overrideWithValue(true),
      _dealsOnce(() => true),
    ]);
    if (!context.mounted) throw StateError('the page is gone');
    _send(context, ref).ignore();
    await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file');
    await tester.pump(const Duration(seconds: 10));
    final sent = _bare(pdfPageLines(Uint8List.fromList(shared.single.bytes)).join());
    final me = ref.read(myMemberProvider).value!;
    // held, as the designer holds it while its page is open
    ref.listenManual(agreementFactsProvider(me.id), (_, _) {});
    final facts = await readAgreementFacts(ref, me.id);
    expect(facts.prices.agreed, isTrue);
    if (!context.mounted) throw StateError('the page is gone');
    for (final said in _saidBy(ownPriceGroups(reportStringsFor(context, l10n: AppLocalizationsFr(), localeName: 'fr'), facts))) {
      expect(sent, contains(_bare(said)));
    }
    final designer = liveReportData(context, ref, 'agreement')!;
    final here = ownPriceGroups(reportStringsFor(context), facts).data;
    for (final field in here.keys) {
      expect(designer[field], here[field], reason: field);
    }
  });

  testWidgets('the business sends nothing while a deal cannot be read, is told why, and sends it afterwards', (tester) async {
    var answering = false;
    final (:context, :ref, :shared) = await pumpLetterBusiness(tester, overrides: [
      priceNegotiationsOnProvider.overrideWithValue(true),
      _dealsOnce(() => answering),
    ]);
    if (!context.mounted) throw StateError('the page is gone');
    _send(context, ref).ignore();
    // a failed read is asked again by itself for a while, before the person is told
    for (var i = 0; i < 120 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text(AppLocalizationsEn().ownPricesNotRead), findsOneWidget);
    expect(shared, isEmpty);
    answering = true;
    await tester.pump(const Duration(seconds: 10));
    if (!context.mounted) throw StateError('the page is gone');
    _send(context, ref).ignore();
    await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file');
    await tester.pump(const Duration(seconds: 10));
    expect(shared, hasLength(1));
  });
}
