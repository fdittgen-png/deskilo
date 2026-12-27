// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fees of the payment providers are taxed, in the books: the step names every provider and what is still open, the
// choice proposes the first open day and explains each kind, a closed day is refused under its field, an answer that got lost
// is asked for with the same request, and a read that fails can be repeated.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/demo/data/provider_fee_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/provider_fees.dart';
import 'package:deskilo/features/money/presentation/books/provider_fee_task.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookPeriod, BookPeriodReason, JsonShapeException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 7, 15);

/// The store of the test: a read that can fail, and a save whose answer is lost or that the server refuses.
class _Fees extends FakeProviderFeeRepository {
  _Fees({super.periods}) : super(today: _today, connected: () => const [PaymentProvider.stripe, PaymentProvider.paypal]);

  bool failRead = false;

  /// Thrown after the choice was kept: the answer never arrived.
  bool loseAnswer = false;

  /// Thrown before anything is kept.
  AppFailure? refusal;
  final requests = <String>[];

  @override
  Future<ProviderFeeSetup> fetch(String workspaceId) async {
    if (failRead) throw Exception('offline');
    return super.fetch(workspaceId);
  }

  @override
  Future<void> choose(
    String workspaceId, {
    required PaymentProvider provider,
    required ProviderFeeKind kind,
    required DateTime from,
    required String requestId,
  }) async {
    requests.add(requestId);
    if (refusal case final refusal?) throw refusal;
    await super.choose(workspaceId, provider: provider, kind: kind, from: from, requestId: requestId);
    if (loseAnswer) {
      loseAnswer = false;
      throw TimeoutException('no answer');
    }
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Opens the books at the step of the fees.
Future<void> _open(WidgetTester tester, _Fees fees, {String vatRegime = 'vat_registered'}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'moneyTab': true, 'invoicing': true, 'accountingBook': true},
  );
  final open = workspace.workspaces.first;
  workspace.workspaces[0] = open.copyWith(vatRegime: vatRegime);
  workspace.sites.add(
    Site(id: 's1', workspaceId: open.id, name: 'Atelier', legalId: '111', countryCode: 'FR', isDefault: true),
  );
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace, providerFees: fees),
        bookProfileRepositoryProvider.overrideWithValue(FakeBookProfileRepository()),
        bookPeriodRepositoryProvider.overrideWithValue(fees.periods ?? FakeBookPeriodRepository(today: _today)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('${Routes.bookChart}?step=fees'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The periods of a business whose books are closed up to the end of June.
FakeBookPeriodRepository _closedToJune() => FakeBookPeriodRepository(today: _today)
  ..periods.add(
    BookPeriod(id: 'p1', from: DateTime(2026, 6), to: DateTime(2026, 6, 30), reason: BookPeriodReason.owner),
  );

void main() {
  testWidgets('a provider without a choice is open; chosen, the line and the step say so', (tester) async {
    final fees = _Fees();
    await _open(tester, fees);
    expect(_key('provider-fees-stripe-open'), findsOneWidget);
    expect(find.text(_en.providerFeeNotChosen), findsNWidgets(2));

    await _tap(tester, 'provider-fees-stripe');
    // the kinds say what they do, above all that the VAT is contained in the fee
    expect(find.text(_en.providerFeeVatOnInvoiceEffect), findsOneWidget);
    expect(_key('provider-fee-first-open-day'), findsOneWidget);
    await _tap(tester, 'provider-fee-vatOnInvoice');
    await _tap(tester, 'provider-fee-save');

    expect(_key('provider-fee-save'), findsNothing);
    expect(_key('provider-fees-stripe-open'), findsNothing);
    expect(_key('provider-fees-paypal-open'), findsOneWidget);
    final kept = (await fees.fetch('w')).providers.firstWhere((p) => p.wire == 'stripe').choices.single;
    expect((kept.kind, kept.from), (ProviderFeeKind.vatOnInvoice, _today));
  });

  testWidgets('nothing is chosen beforehand, and saving without a kind says what is missing', (tester) async {
    final fees = _Fees();
    await _open(tester, fees);
    await _tap(tester, 'provider-fees-paypal');
    await _tap(tester, 'provider-fee-save');
    expect(find.text(_en.providerFeeKindMissing), findsOneWidget);
    expect(fees.requests, isEmpty);
  });

  testWidgets('the first open day is proposed; a day the server finds closed is refused under it', (tester) async {
    final fees = _Fees(periods: _closedToJune());
    await _open(tester, fees);
    await _tap(tester, 'provider-fees-stripe');
    final proposed = tester.widget<Text>(_key('provider-fee-first-open-day')).data!;
    expect(proposed, contains('2026'));
    expect(tester.widget<ProviderFeeTask>(find.byType(ProviderFeeTask)).firstOpenDay, DateTime(2026, 7));
    await _tap(tester, 'provider-fee-vatFree');
    // July is closed while the task stands open
    fees.periods!.periods.add(
      BookPeriod(id: 'p2', from: DateTime(2026, 7), to: DateTime(2026, 7, 10), reason: BookPeriodReason.owner),
    );
    await _tap(tester, 'provider-fee-save');
    expect(find.textContaining('The books are closed up to'), findsOneWidget);
    expect(_key('provider-fee-save'), findsOneWidget);
    expect((await fees.fetch('w')).providers.every((p) => p.choices.isEmpty), isTrue);
  });

  testWidgets('without the right nothing is saved and the task stays with the reason', (tester) async {
    final fees = _Fees()..refusal = const Refusal(message: 'not allowed', code: PgCode.insufficientPrivilege);
    await _open(tester, fees);
    await _tap(tester, 'provider-fees-stripe');
    await _tap(tester, 'provider-fee-vatFree');
    await _tap(tester, 'provider-fee-save');
    expect(_key('provider-fee-save'), findsOneWidget);
    expect(find.textContaining('not allowed'), findsNothing);
    expect((await fees.fetch('w')).allChosen, isFalse);
  });

  testWidgets('an answer that got lost is asked for with the same request, and the choice stands once', (tester) async {
    final fees = _Fees()..loseAnswer = true;
    await _open(tester, fees);
    await _tap(tester, 'provider-fees-stripe');
    await _tap(tester, 'provider-fee-reverseCharge');
    await _tap(tester, 'provider-fee-save');
    expect(_key('provider-fee-save'), findsOneWidget);
    await _tap(tester, 'provider-fee-save');
    expect(_key('provider-fee-save'), findsNothing);
    expect(fees.requests, hasLength(2));
    expect(fees.requests.toSet(), hasLength(1));
    expect((await fees.fetch('w')).providers.firstWhere((p) => p.wire == 'stripe').choices, hasLength(1));
  });

  testWidgets('a read that fails is no answer: it offers Try again, and the providers come back', (tester) async {
    final fees = _Fees()..failRead = true;
    await _open(tester, fees);
    expect(_key('provider-fees-none'), findsNothing);
    fees.failRead = false;
    await _tap(tester, 'provider-fees-retry');
    expect(_key('provider-fees-stripe'), findsOneWidget);
  });

  testWidgets('a business without VAT reads that every fee is an expense, and may still choose', (tester) async {
    await _open(tester, _Fees(), vatRegime: 'exempt');
    expect(_key('provider-fees-no-vat'), findsOneWidget);
    expect(_key('provider-fees-stripe'), findsOneWidget);
  });

  test('the store of the Demo keeps the server\'s rules: a closed day, one request once, a later choice beside the first', () async {
    final fees = _Fees(periods: _closedToJune());
    Future<void> choose(ProviderFeeKind kind, DateTime from, String request) =>
        fees.choose('w', provider: PaymentProvider.stripe, kind: kind, from: from, requestId: request);

    expect((await fees.fetch('w')).firstOpenDay, DateTime(2026, 7));
    await expectLater(
      choose(ProviderFeeKind.vatFree, DateTime(2026, 6, 30), 'a'),
      throwsA(isA<Refusal>().having((e) => e.code, 'code', DkCode.dkb08).having((e) => e.details, 'day', contains('2026-06-30'))),
    );
    await choose(ProviderFeeKind.vatFree, DateTime(2026, 7), 'b');
    await choose(ProviderFeeKind.vatOnInvoice, DateTime(2026, 7), 'b');
    await choose(ProviderFeeKind.vatOnInvoice, DateTime(2026, 8), 'c');
    expect((await fees.fetch('w')).providers.firstWhere((p) => p.wire == 'stripe').choices, [
      (kind: ProviderFeeKind.vatOnInvoice, from: DateTime(2026, 8)),
      (kind: ProviderFeeKind.vatFree, from: DateTime(2026, 7)),
    ]);
  });

  test('the answer of the server is read; without the first open day there is nothing to propose', () {
    final setup = ProviderFeeSetup.fromJson({
      'first_open_day': '2026-07-01',
      'providers': [
        {
          'provider': 'stripe',
          'choices': [
            {'kind': 'vat_free', 'effective_from': '2026-07-01'},
            {'kind': 'something_new', 'effective_from': '2026-01-01'},
          ],
        },
        {'provider': 'nobody_knows', 'choices': <Object?>[]},
      ],
    });
    expect(setup.providers.first.choices.map((c) => c.kind), [ProviderFeeKind.vatFree, null]);
    expect((setup.providers.last.provider, setup.allChosen), (null, false));
    expect(() => ProviderFeeSetup.fromJson(const {'providers': <Object?>[]}), throwsA(isA<JsonShapeException>()));
  });
}
