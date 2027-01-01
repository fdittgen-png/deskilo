// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- the composer of a standalone invoice, driven as a person does
// at a phone and at a desk window, on the Demo's own composition: choose the
// customer, enter 1.5 hours, check the invoice the server would freeze, issue
// it and land on the stored invoice; an unreadable quantity is refused with
// its name and nothing is issued; the screen explains itself when the feature
// is off.
import 'dart:async';

import 'package:deskilo/core/backend/open_requests.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/application/issue_standalone_invoice.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show invoiceQueriesProvider, invoicesProvider, vatRatesProvider;
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/real_async.dart';
import '../../helpers/replacing_overrides.dart';

/// The Demo keeps timers running, so the screen never idles: a few frames are
/// all a tap or a typed value needs.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Prices that answer when the test says so.
class _HeldPrices implements LinePriceReader {
  final asked = <LinePriceQuestion>[];
  final held = <Completer<String>>[];

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    asked.add(question);
    final answer = Completer<String>();
    held.add(answer);
    final price = await answer.future;
    return ConfiguredLinePrice(unitPrice: price, price: LinePrice(LinePriceSource.list, listUnitPrice: price));
  }
}

/// The checks of an invoice, each answered once [answered] is over.
class _HeldIssuance implements StandaloneIssuance {
  const _HeldIssuance(this.issuance, this.answered);

  final StandaloneIssuance issuance;
  final Future<void> answered;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<CommandOutcome<CheckedDraft>> check({
    required String workspaceId,
    required StandaloneDraft draft,
    required FirstSave<StandaloneDraft, CheckedDraft> first,
  }) async {
    final outcome = await issuance.check(workspaceId: workspaceId, draft: draft, first: first);
    await answered;
    return outcome;
  }
}

/// Saves as the Demo does and keeps what it saved; while [loses] the draft is there and the answer does not come.
class _LostDrafts implements StandaloneInvoiceCommands {
  _LostDrafts(this.commands);

  final StandaloneInvoiceCommands commands;
  final ids = <String?>[];
  final saved = <StandaloneSaved>[];
  bool loses = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<StandaloneSaved> saveDraft({required String workspaceId, required StandaloneDraft draft}) async {
    ids.add(draft.requestId);
    saved.add(await commands.saveDraft(workspaceId: workspaceId, draft: draft));
    if (loses) throw TimeoutException('the answer is lost');
    return saved.last;
  }

  @override
  Future<PreviewedDocument> preview({required String workspaceId, required String draftId, required int revision}) =>
      commands.preview(workspaceId: workspaceId, draftId: draftId, revision: revision);
}

/// A server too slow for the first issue: it stops and undoes everything. It saves and previews as the Demo does.
class _SlowIssue implements StandaloneInvoiceCommands {
  _SlowIssue(this.commands, this.sent);

  final StandaloneInvoiceCommands commands;

  /// The request ids received, in order.
  final List<String> sent;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<StandaloneSaved> saveDraft({required String workspaceId, required StandaloneDraft draft}) =>
      commands.saveDraft(workspaceId: workspaceId, draft: draft);

  @override
  Future<PreviewedDocument> preview({required String workspaceId, required String draftId, required int revision}) =>
      commands.preview(workspaceId: workspaceId, draftId: draftId, revision: revision);

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) async {
    sent.add(requestId);
    if (sent.length == 1) {
      throw const PostgrestException(message: 'statement timeout', code: PgCode.queryCanceled);
    }
    return commands.issue(workspaceId: workspaceId, draftId: draftId, revision: revision, requestId: requestId);
  }
}

void main() {
  late DemoFixture fixture;
  late ProviderContainer container;

  Future<void> open(WidgetTester tester, Size size, {bool featureOn = true, List<Override> extra = const []}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // built and awaited in the real zone: the demo's providers run on real
    // timers that the test's fake clock never fires
    await tester.runAsync(() async {
      fixture = DemoFixture.build();
      // the feature off where the screen opens: the head, its switch turned off as the owner does (#4369: Leipzig turns
      // it on with the German TSE's chain, so it is no longer the space without it)
      if (!featureOn) await fixture.workspaces.setFeatureFlags(demoFirstSpaceId, {'standaloneInvoicing': false});
      container = ProviderContainer(overrides: replacingOverrides(demoOverrides(fixture), [dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()), ...extra]))
        ..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      await container.read(currentWorkspaceProvider.future);
      await container.read(workspaceMembersProvider.future);
      await container.read(memberNamesProvider.future);
      // what the reads above set off comes to rest here: a refresh begun outside the test's clock is not finished by it
      await container.pump();
      await untilReal(() => !container.read(memberNamesProvider).isLoading, what: 'the names read again');
    });
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const StandaloneInvoiceScreen()),
        GoRoute(path: '/invoices/:id', builder: (_, s) => Text('invoice ${s.pathParameters['id']}')),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      ),
    );
    await settle(tester);
    // the first screen of a session waits for its workspace
    for (var i = 0; featureOn && i < 60 && find.byKey(const ValueKey('standalone-customer')).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The customer is chosen through the field's own callback: the menu is the
  /// framework's, and what is tested here is what the screen does with a choice.
  Future<void> chooseCustomer(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('standalone-customer')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    final members = container.read(workspaceMembersProvider).value ?? const [];
    final id = members.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk).id;
    tester
        .widget<DocumentCustomerField>(find.byType(DocumentCustomerField))
        .onChanged(id);
    await settle(tester);
  }

  /// A long form builds its lower rows lazily: scroll to the one asked for.
  Future<Finder> reveal(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await settle(tester);
    return f;
  }

  Future<void> fillLine(WidgetTester tester, {required String quantity}) async {
    await tester.enterText(await reveal(tester, 'standalone-line-0-description'), 'Consulting');
    await tester.enterText(await reveal(tester, 'standalone-line-0-quantity'), quantity);
    await tester.enterText(await reveal(tester, 'standalone-line-0-price'), '80');
    await settle(tester);
  }

  Future<void> tapVisible(WidgetTester tester, String key) async {
    await tester.tap(await reveal(tester, key));
    await settle(tester);
  }

  /// The due date the composer shows.
  Future<DateTime?> dueShown(WidgetTester tester) async =>
      tester.widget<AppDateField>(await reveal(tester, 'standalone-due-date')).value;

  for (final (name, size) in [('a phone', const Size(390, 844)), ('a desk window', const Size(1440, 900))]) {
    testWidgets('on $name: 1.5 hours is checked, issued and opened', (tester) async {
      await open(tester, size);
      final issue = tester.widget<FilledButton>(await reveal(tester, 'standalone-issue'));
      expect(issue.onPressed, isNull, reason: 'nothing to issue before an invoice was checked');
      await chooseCustomer(tester);
      await fillLine(tester, quantity: '1.5');
      await tapVisible(tester, 'standalone-check');
      expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
      expect(find.textContaining('1.5'), findsWidgets, reason: 'the exact quantity the server froze');
      await tapVisible(tester, 'standalone-issue');
      expect(find.textContaining('invoice inv-'), findsOneWidget, reason: 'the stored invoice is opened');
    });
  }

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('${size.width.toInt()} wide: a server too slow to issue is said, the checked invoice stands, Issue sends it again', (tester) async {
      final sent = <String>[];
      await open(
        tester,
        size,
        extra: [
          standaloneIssuanceProvider.overrideWith(
            (ref) => StandaloneIssuance(
              _SlowIssue(ref.watch(standaloneInvoiceCommandsProvider), sent),
              ref.watch(invoiceQueriesProvider),
            ),
          ),
        ],
      );
      await chooseCustomer(tester);
      await fillLine(tester, quantity: '1.5');
      await tapVisible(tester, 'standalone-check');
      await tapVisible(tester, 'standalone-issue');
      expect(sent, hasLength(1), reason: 'never sent again by itself');
      expect(find.byKey(const ValueKey('standalone-unknown')), findsNothing, reason: 'there is nothing to look for');
      expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
      expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapVisible(tester, 'standalone-issue');
      expect(sent, hasLength(2));
      expect(sent.last, sent.first);
      expect(find.textContaining('invoice inv-'), findsOneWidget);
    });
  }

  for (final edits in [false, true]) {
    testWidgets('checked again after a lost answer${edits ? ' and a correction' : ''} there is one draft', (tester) async {
      late final _LostDrafts drafts;
      await open(
        tester,
        const Size(1440, 2400),
        extra: [
          standaloneIssuanceProvider.overrideWith(
            (ref) => StandaloneIssuance(
              drafts = _LostDrafts(ref.watch(standaloneInvoiceCommandsProvider)),
              ref.watch(invoiceQueriesProvider),
            ),
          ),
        ],
      );
      await chooseCustomer(tester);
      await fillLine(tester, quantity: '1.5');
      await tapVisible(tester, 'standalone-check');
      expect(find.textContaining('it is recorded only once'), findsOneWidget);
      expect(find.byKey(const ValueKey('standalone-preview')), findsNothing);
      drafts.loses = false;
      if (edits) await tester.enterText(await reveal(tester, 'standalone-line-0-quantity'), '2');
      await tapVisible(tester, 'standalone-check');
      expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
      expect({for (final s in drafts.saved) s.draftId}, hasLength(1));
      expect(drafts.ids.take(2).toSet(), hasLength(1), reason: 'the first draft is asked for again');
      expect(drafts.saved, hasLength(edits ? 3 : 2), reason: 'a correction is written on the draft that is there');
      expect(drafts.saved.last.revision > drafts.saved.first.revision, edits);
    });
  }

  testWidgets('the invoice issued by hand is in the list of invoices that was read before', (tester) async {
    await open(tester, const Size(1440, 900));
    // the menu's count of what waits keeps the list alive for the whole session
    container.listen(invoicesProvider, (_, _) {});
    Set<String> listed() => {...?container.read(invoicesProvider).value?.map((invoice) => invoice.id)};
    await untilRealAndPumped(tester, () => container.read(invoicesProvider).hasValue, what: 'the list of invoices');
    final before = listed();
    await chooseCustomer(tester);
    await fillLine(tester, quantity: '1');
    await tapVisible(tester, 'standalone-check');
    await tapVisible(tester, 'standalone-issue');
    final opened = tester.widget<Text>(find.textContaining('invoice inv-')).data!.substring('invoice '.length);
    expect(before, isNot(contains(opened)));
    // the page that opens looks its invoice up in this list
    await untilRealAndPumped(tester, () => listed().contains(opened), what: 'the new invoice in the list');
  });

  testWidgets('a price that arrives while the invoice is checked makes the answer stale', (tester) async {
    final prices = _HeldPrices();
    final answered = Completer<void>();
    await open(
      tester,
      const Size(1440, 2400),
      extra: [
        linePriceReaderProvider.overrideWithValue(prices),
        standaloneIssuanceProvider.overrideWith(
          (ref) => _HeldIssuance(
            StandaloneIssuance(ref.watch(standaloneInvoiceCommandsProvider), ref.watch(invoiceQueriesProvider)),
            answered.future,
          ),
        ),
      ],
    );
    await chooseCustomer(tester);
    // an item the Demo keeps in stock and sells: the check accepts no other
    final goods = tester.widget<AppDropdownField<String?>>(await reveal(tester, 'standalone-line-0-goods'));
    goods.onChanged!(goods.items.firstWhere((i) => i.$1 != null).$1);
    await settle(tester);
    await tester.enterText(await reveal(tester, 'standalone-line-0-quantity'), '2');
    prices.held.last.complete('4');
    await settle(tester);
    expect(find.text('4.00'), findsOneWidget);

    // another service date: its price is on the way while the invoice is checked
    tester.widget<AppDateField>(await reveal(tester, 'standalone-service-date')).onChanged((date: DateTime(2026, 11, 2), problem: null));
    await settle(tester);
    expect(prices.asked.last.onDate, DateTime(2026, 11, 2));
    await tapVisible(tester, 'standalone-check');
    prices.held.last.complete('5');
    await settle(tester);
    answered.complete();
    await settle(tester);
    expect(find.text('5.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('standalone-preview')), findsNothing, reason: 'it was checked at the price before');
    expect(tester.getSemantics(await reveal(tester, 'standalone-issue')), isSemantics(isButton: true, isEnabled: false));

    await tapVisible(tester, 'standalone-check');
    expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
  });

  testWidgets('an unreadable quantity is refused by name and nothing is issued', (tester) async {
    await open(tester, const Size(390, 844));
    await chooseCustomer(tester);
    await fillLine(tester, quantity: '0.0000001');
    await tapVisible(tester, 'standalone-check');
    expect(await reveal(tester, 'standalone-missing'), findsOneWidget);
    expect(find.textContaining('Line 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('standalone-preview')), findsNothing);
    final issue = tester.widget<FilledButton>(await reveal(tester, 'standalone-issue'));
    expect(issue.onPressed, isNull);
  });

  testWidgets("the business's missing address is entered from the refused check, which then runs again", (tester) async {
    await open(tester, const Size(1440, 900));
    fixture.money.invoiceMissing = const ['seller_address'];
    // the owner's rights, as the app holds them long before an invoice is written
    await tester.runAsync(() => container.read(myMemberProvider.future));
    expect(container.read(mayChangeLegalIdentityProvider), isTrue);
    await chooseCustomer(tester);
    await fillLine(tester, quantity: '1');
    await tapVisible(tester, 'standalone-check');
    final banner = await reveal(tester, 'standalone-missing');
    await tester.tap(find.descendant(of: banner, matching: find.byKey(const ValueKey('inline-banner-action'))));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('legal-identity-street')), '4 rue des Lilas');
    await tester.enterText(find.byKey(const ValueKey('legal-identity-postal-code')), '34120');
    await tester.enterText(find.byKey(const ValueKey('legal-identity-city')), 'Pézenas');
    // the Demo business charges VAT and never confirmed it: the answer is asked along, and its number
    await tester.enterText(find.byKey(const ValueKey('seller-facts-vat-id')), 'FR12812345678');
    fixture.money.invoiceMissing = const [];
    await tester.tap(find.byKey(const ValueKey('seller-facts-save')));
    // the save and the check after it answer on the Demo's real timers
    String street() => container.read(currentWorkspaceProvider).value?.street ?? '';
    bool judged() => find.byKey(const ValueKey('standalone-preview')).evaluate().isNotEmpty;
    for (var i = 0; i < 400 && !(judged() && street() == '4 rue des Lilas'); i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(tester);
    expect(find.byKey(const ValueKey('seller-facts-save')), findsNothing);
    expect(street(), '4 rue des Lilas');
    expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
    expect(find.byKey(const ValueKey('standalone-missing')), findsNothing);
  });

  testWidgets('after "We charge VAT" a line offers the usual rates of the country, the standard one by default', (tester) async {
    await open(tester, const Size(1440, 900));
    // the business as it starts: no answer, no rate
    final spaces = fixture.workspaces.workspaces;
    final mine = spaces.indexWhere((w) => w.id == container.read(currentWorkspaceProvider).value!.id);
    spaces[mine] = spaces[mine].copyWith(countryCode: 'FR', vatRegime: 'not_subject', vatRegimeConfirmedAt: null, vatId: '');
    fixture.money
      ..vatRates = []
      ..invoiceMissing = const ['seller_regime_unconfirmed'];
    container
      ..invalidate(myWorkspacesProvider)
      ..invalidate(vatRatesProvider);
    // the Demo answers on real timers
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 400 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(done(), isTrue);
    }

    await until(() => container.read(currentWorkspaceProvider).value?.vatRegime == 'not_subject');
    await tester.runAsync(() => container.read(myMemberProvider.future));
    await chooseCustomer(tester);
    await fillLine(tester, quantity: '1');
    expect(find.byKey(const ValueKey('standalone-line-0-rate')), findsNothing);
    await tapVisible(tester, 'standalone-check');
    final banner = await reveal(tester, 'standalone-missing');
    await tester.tap(find.descendant(of: banner, matching: find.byKey(const ValueKey('inline-banner-action'))));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('seller-facts-regime-vat_registered')));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('seller-facts-vat-id')), 'FR12812345678');
    fixture.money.invoiceMissing = const [];
    await tester.tap(find.byKey(const ValueKey('seller-facts-save')));
    await until(() => fixture.money.vatRates.isNotEmpty && container.read(businessChargesVatProvider));
    await until(() => find.byKey(const ValueKey('standalone-preview')).evaluate().isNotEmpty);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('standalone-line-0-rate')), -200, scrollable: find.byType(Scrollable).first);
    final rate = tester.widget<AppDropdownField<String?>>(find.byKey(const ValueKey('standalone-line-0-rate')));
    expect(rate.items, hasLength(5), reason: 'the default and the four rates of France');
    expect(rate.value, isNull, reason: "the business's default rate, without a choice");
    expect(fixture.money.defaultVatPercent, 20);
  });

  testWidgets('an edit after the check withdraws the preview: the checked revision is the issued one', (tester) async {
    await open(tester, const Size(390, 844));
    await chooseCustomer(tester);
    await fillLine(tester, quantity: '1');
    await tapVisible(tester, 'standalone-check');
    expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
    await tester.enterText(await reveal(tester, 'standalone-line-0-quantity'), '2');
    await settle(tester);
    expect(find.byKey(const ValueKey('standalone-preview')), findsNothing);
    expect(tester.widget<FilledButton>(await reveal(tester, 'standalone-issue')).onPressed, isNull);
  });

  testWidgets("#4862 the composer offers the business's day as the service date and its default payment terms after it", (tester) async {
    await open(tester, const Size(390, 844), extra: [invoiceDueDaysProvider.overrideWithValue(21)]);
    // The business's calendar day of the Demo's clock, not the device's: the two differ near midnight.
    final zone = container.read(currentWorkspaceProvider).value!.timezone;
    final day = businessDateOf(container.read(clockProvider).now(), zone);
    expect(tester.widget<AppDateField>(await reveal(tester, 'standalone-service-date')).value, day);
    expect(await dueShown(tester), addCalendarDays(day, 10),
        reason: "the Demo business's default profile is Net 10; the reminder delay is not a payment term");
  });

  testWidgets('#4862 while the business keeps no profiles the registered term follows the service date', (tester) async {
    await open(tester, const Size(390, 844),
        extra: [invoiceDueDaysProvider.overrideWithValue(21), paymentTermProfilesOnProvider.overrideWithValue(false)]);
    final zone = container.read(currentWorkspaceProvider).value!.timezone;
    final day = businessDateOf(container.read(clockProvider).now(), zone);
    expect(await dueShown(tester), addCalendarDays(day, 21));
  });

  /// #4712 -- names [choice] (a profile's name, or the customer's terms) in the invoice's payment terms, as a person picks it.
  Future<void> chooseTerms(WidgetTester tester, String choice) async {
    await tester.tap(await reveal(tester, 'standalone-terms'));
    await settle(tester);
    await tester.tap(find.text(choice).last);
    await settle(tester);
  }

  testWidgets("#4712 the invoice follows the customer's terms until it names a profile, whose due date it then proposes", (tester) async {
    await open(tester, const Size(390, 844), extra: [invoiceDueDaysProvider.overrideWithValue(21)]);
    final zone = container.read(currentWorkspaceProvider).value!.timezone;
    final day = businessDateOf(container.read(clockProvider).now(), zone);
    expect(await reveal(tester, 'standalone-terms'), findsOneWidget);
    expect(find.text("The customer's terms"), findsOneWidget, reason: "none named: the customer's own");
    // the Demo business's starter profile `p_45eom`: 45 days, end of month
    await chooseTerms(tester, '45 days end of month');
    expect(await dueShown(tester), paymentTermDueOn(day, 45, endOfMonth: true));
    await chooseTerms(tester, "The customer's terms");
    expect(await dueShown(tester), addCalendarDays(day, 10), reason: "back to the customer's terms: the business's default, Net 10");
  });

  testWidgets('#4712 #4715 an invoice that names its terms is checked and issued, and freezes them as the server does', (tester) async {
    await open(tester, const Size(1440, 900));
    await chooseCustomer(tester);
    await chooseTerms(tester, '45 days end of month');
    await fillLine(tester, quantity: '1');
    await tapVisible(tester, 'standalone-check');
    expect(await reveal(tester, 'standalone-preview'), findsOneWidget);
    await tapVisible(tester, 'standalone-issue');
    expect(find.textContaining('invoice inv-'), findsOneWidget);
    final id = RegExp(r'invoice (\S+)').firstMatch(tester.widget<Text>(find.textContaining('invoice inv-')).data!)!.group(1);
    final issued = fixture.money.invoices.firstWhere((i) => i.id == id);
    final frozen = issued.legalClauses?.terms;
    expect((frozen?.dueDays, frozen?.endOfMonth, frozen?.discountPercent), (45, true, 2),
        reason: "the named profile is the invoice's, so it prints those terms");
  });

  testWidgets('with the feature off the screen says so', (tester) async {
    await open(tester, const Size(390, 844), featureOn: false);
    expect(find.byKey(const ValueKey('standalone-check')), findsNothing);
    expect(find.textContaining('not switched on'), findsOneWidget);
  });
}
