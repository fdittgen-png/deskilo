// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The workspace's LEGAL IDENTITY (0069) — the data EN 16931 cannot do
// without. The screen asks for the VAT regime first because the regime
// decides which identifier the norm demands: a registration number
// outside the scope of VAT (BR-O-02 forbids a tax id there), a VAT number
// when exempt (BR-E-02 requires one).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/installed_reference_shims.dart';
import '../../helpers/mock_providers.dart';

/// A dropdown menu opens and closes within this.
const _menuAnimation = Duration(milliseconds: 400);

Future<FakeWorkspaceRepository> pumpIdentity(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
  DemoMoney? money,
  Size size = const Size(800, 1600),
}) async {
  workspace ??= FakeWorkspaceRepository.withWorkspace();
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, money: money),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/legal-identity'));
  await tester.pumpAndSettle();
  return workspace;
}

/// The #480 mention fields sit below the identity — scroll a field into
/// view before touching it.
Future<void> reveal(WidgetTester tester, Key key) async {
  // The form is built whole (a column, not a lazy list): the target exists
  // before it is on screen, so drag the form's own scrollable (the vertical
  // one around the target) until the target can be hit.
  final target = find.byKey(key);
  final scrollable = find
      .ancestor(of: target, matching: find.byType(Scrollable))
      .last;
  await tester.dragUntilVisible(
    target.hitTestable(),
    scrollable,
    const Offset(0, -120),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('#4644 at ${width.toInt()}: the VAT status, the address and the mentions are sections, each name '
        'beside its card at the desk, and Save stays in view', (tester) async {
      await pumpIdentity(tester, size: Size(width, 1000));
      for (final section in const ['status', 'address', 'mentions', 'einvoice']) {
        expect(find.byKey(ValueKey('legal-identity-section-$section')), findsOneWidget);
      }
      if (width >= 1024) {
        final card = tester.getRect(find.byKey(const ValueKey('legal-identity-card-status')));
        expect(tester.getRect(find.text('VAT status')).right, lessThanOrEqualTo(card.left));
      }
      expect(tester.getRect(find.byKey(const ValueKey('legal-identity-save'))).bottom, lessThanOrEqualTo(1000));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'outside VAT the screen has both numbers, and saving persists the '
      'identity and the usual rates of the country', (tester) async {
    final money = DemoMoney()..vatRates = const [];
    final french = FakeWorkspaceRepository.withWorkspace();
    french.workspaces[0] = french.workspaces[0].copyWith(countryCode: 'FR');
    final workspace = await pumpIdentity(tester, workspace: french, money: money);

    expect(find.byKey(const ValueKey('legal-identity-legal-id')),
        findsOneWidget);
    expect(find.text('Company registration number (SIREN)'), findsOneWidget);
    expect(find.byKey(const ValueKey('legal-identity-vat-id')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-legal-id')),
      '812345678',
    );
    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-city')),
      'Pézenas',
    );
    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-postal-code')),
      '34120',
    );
    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    final saved = workspace.workspaces.single;
    expect(saved.legalId, '812345678');
    expect(saved.city, 'Pézenas');
    expect(saved.postalCode, '34120');
    expect(saved.vatRegime, 'not_subject');
    expect(find.text('Legal identity saved.'), findsOneWidget);
    // a business without VAT still buys with VAT
    expect(money.vatRates.map((rate) => rate.percent), [20, 10, 5.5, 2.1]);
    expect(money.vatRates.where((rate) => rate.isDefault).single.percent, 20);
  });

  testWidgets(
      'a small business prints its legal text, or one of its own',
      (tester) async {
    final french = FakeWorkspaceRepository.withWorkspace();
    french.workspaces[0] = french.workspaces[0].copyWith(countryCode: 'FR');
    final workspace = await pumpIdentity(tester, workspace: french);

    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We are below the limit for small businesses').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('legal-identity-vat-id')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('legal-identity-legal-id')),
        findsOneWidget);
    expect(find.textContaining('art. 293 B du CGI'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('legal-identity-other-text')));
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-vat-id')),
      'FR12812345678',
    );
    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-reason')),
      'Franchise en base de TVA',
    );
    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    final saved = workspace.workspaces.single;
    expect(saved.vatRegime, 'exempt');
    expect(saved.vatId, 'FR12812345678');
    expect(saved.taxExemptionReason, 'Franchise en base de TVA');
  });

  testWidgets('an Italian business without VAT chooses art. 86 and leaves it again', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    repo.workspaces[0] = repo.workspaces[0].copyWith(countryCode: 'IT', vatRegime: 'exempt');
    await pumpIdentity(tester, workspace: repo);
    for (final (choice, stored) in const [('associations', 'associations'), ('ordinary', null)]) {
      await tester.ensureVisible(find.byKey(ValueKey('legal-identity-flat-rate-$choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('legal-identity-flat-rate-$choice')));
      await tester.pump();
      await reveal(tester, const ValueKey('legal-identity-save'));
      await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
      await tester.pump();
      await tester.pump(_menuAnimation);
      expect(repo.workspaces.single.invoiceLegal['flat_rate_regime'], stored);
    }
  });

  testWidgets('three changes of the answer about VAT keep both numbers', (tester) async {
    final workspace = await pumpIdentity(tester);
    await tester.enterText(find.byKey(const ValueKey('legal-identity-legal-id')), '812345678');
    await tester.enterText(find.byKey(const ValueKey('legal-identity-vat-id')), 'FR12812345678');
    for (final answer in const ['vat_registered', 'exempt', 'vat_registered']) {
      await tester.tap(find.byKey(ValueKey('legal-identity-regime-$answer')));
      await tester.pump();
    }
    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pump();
    await tester.pump(_menuAnimation);

    final saved = workspace.workspaces.single;
    expect(saved.vatRegime, 'vat_registered');
    expect(saved.vatId, 'FR12812345678');
    expect(saved.legalId, '812345678');
  });

  // #4656 -- a refused e-invoice address is said where the person is, not only on its field far above.
  testWidgets('a refused save says its first problem on screen', (tester) async {
    final workspace = await pumpIdentity(tester);
    // an identifier with no scheme of the list is refused
    await reveal(tester, const ValueKey('legal-identity-einvoice-endpoint'));
    await tester.enterText(find.byKey(const ValueKey('legal-identity-einvoice-endpoint')), 'x');
    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsOneWidget, reason: 'the refusal is said at the button');
    expect(workspace.workspaces.single.invoiceLegal['einvoice_endpoint_id'], isNot('x'), reason: 'nothing was saved');
  });

  testWidgets(
      'declaring a VAT-charging workspace warns that the XML export stays '
      'off — the app cannot break VAT down per position', (tester) async {
    await pumpIdentity(tester);

    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We charge VAT').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('legal-identity-vat-warning')),
        findsOneWidget);
  });

  // #4658 -- a business whose only rate is switched off has no rate in force, and is warned as one without a rate.
  testWidgets('a VAT-charging business whose only rate is switched off is '
      'warned', (tester) async {
    await pumpIdentity(
      tester,
      money: DemoMoney()
        ..vatRates = const [
          VatRate(id: 'v-old', label: 'Old standard', percent: 19.6, isDefault: true, active: false),
        ],
    );
    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pump();
    await tester.pump(_menuAnimation);
    await tester.tap(find.text('We charge VAT').last);
    await tester.pump();
    await tester.pump(_menuAnimation);
    expect(find.byKey(const ValueKey('legal-identity-vat-warning')), findsOneWidget);
    expect(find.textContaining('Old standard'), findsNothing);
  });

  testWidgets(
      'the invoice-mention fields save into invoice_legal, and empty '
      'clauses fall back to statutory defaults on the document (#480)',
      (tester) async {
    final workspace = await pumpIdentity(tester);

    // #4535 — the legal form is picked from the country's list, the capital typed beside it
    await reveal(tester, const ValueKey('legal-identity-form-pick'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-form-pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('legal-form-gmbh')).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('legal-identity-capital')), '7500');
    await tester.pump();
    await reveal(tester, const ValueKey('legal-identity-registration'));
    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-registration')),
      'RCS Saint-Brieuc 680 357 910',
    );
    await reveal(tester, const ValueKey('legal-identity-insurance'));
    await tester.enterText(
      find.byKey(const ValueKey('legal-identity-insurance')),
      'Assurance Pro — France métropolitaine',
    );
    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    final legal = InvoiceLegal.fromJson(
        workspace.workspaces.single.invoiceLegal);
    expect(legal.legalFormCode, 'gmbh');
    expect(legal.shareCapitalCents, 750000);
    expect(legal.legalForm, startsWith('GmbH'), reason: 'the mention printed is composed from the form and the capital');
    expect(legal.registration, 'RCS Saint-Brieuc 680 357 910');
    expect(legal.insurance, 'Assurance Pro — France métropolitaine');
    // The clauses the owner left empty stay empty in STORAGE — the
    // statutory defaults are applied at render time, per locale.
    expect(legal.paymentTerms, '');
    expect(legal.latePenalty, '');
  });

  testWidgets(
      'declaring the workspace an ASSOCIATION saves seller_kind and '
      'adapts the hints (RNA, no B2B clauses) (#484)', (tester) async {
    final workspace = await pumpIdentity(tester);

    await reveal(tester, const ValueKey('legal-identity-kind'));
    await tester.tap(find.text('Association (non-profit)'));
    await tester.pumpAndSettle();

    // The hints now speak association: RNA instead of a trade register.
    // #1916 — the clauses follow the CUSTOMERS' capacity, stated apart.
    expect(find.textContaining('RNA W123456789'), findsOneWidget);
    await reveal(tester, const ValueKey('legal-identity-capacity'));
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('legal-identity-capacity')),
        matching: find.text('Business')));
    await tester.pumpAndSettle();

    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    final legal = InvoiceLegal.fromJson(
        workspace.workspaces.single.invoiceLegal);
    expect(legal.sellerKind, 'association');
    expect(legal.isAssociation, isTrue);
    expect(legal.customerCapacity, 'business');
  });

  testWidgets(
      'a VAT-registered workspace chooses WHEN the tax falls due, and the '
      'choice is stored on the wire key the invoice reads (#896)',
      (tester) async {
    final workspace = await pumpIdentity(tester);

    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We charge VAT').last);
    await tester.pumpAndSettle();

    await reveal(tester, const ValueKey('legal-identity-exigibility'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-exigibility')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('On receipts (cash)').last);
    await tester.pumpAndSettle();

    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    final legal =
        InvoiceLegal.fromJson(workspace.workspaces.single.invoiceLegal);
    // #2355 — a German space offers its Soll rule (the service month) as
    // the legal default and Ist-Versteuerung as the option; the cash
    // choice is stored with the two-value key the invoice snapshot reads.
    expect(legal.vatTaxPoint, VatTaxPointOption.cash);
    expect(legal.taxPointBasis('DE').onReceipts, isTrue);
    expect(workspace.workspaces.single.invoiceLegal['vat_exigibility'],
        'payment');
  });

  testWidgets(
      'a VAT-registered workspace stores how often it files its return '
      '(#2357)', (tester) async {
    final workspace = await pumpIdentity(tester);

    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We charge VAT').last);
    await tester.pumpAndSettle();

    const field = ValueKey('legal-identity-declaration-period');
    await reveal(tester, field);
    await tester.tap(find.byKey(field));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly').last);
    await tester.pumpAndSettle();

    await reveal(tester, const ValueKey('legal-identity-save'));
    await tester.tap(find.byKey(const ValueKey('legal-identity-save')));
    await tester.pumpAndSettle();

    expect(workspace.workspaces.single.invoiceLegal['vat_declaration_period'],
        'month');
    expect(
        InvoiceLegal.fromJson(workspace.workspaces.single.invoiceLegal)
            .declarationPeriod,
        VatDeclarationPeriod.month);
  });

  testWidgets(
      'a workspace outside the scope of VAT is never asked when its tax '
      'falls due — it has none (#896)', (tester) async {
    await pumpIdentity(tester);

    expect(find.byKey(const ValueKey('legal-identity-exigibility')),
        findsNothing);
  });

  testWidgets(
      '#919 — an ASSOCIATION that picks the exempt scheme is told to pick '
      'out-of-scope instead: exempt demands a VAT number a non-profit '
      'does not have, and the e-invoice would be refused for it',
      (tester) async {
    await pumpIdentity(tester);

    await reveal(tester, const ValueKey('legal-identity-kind'));
    await tester.tap(find.text('Association (non-profit)'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('legal-identity-association-regime')),
        findsNothing,
        reason: 'out of scope is the default and is correct');

    // Back UP to the regime: the list builds lazily, and the kind sits
    // far enough below it that the regime is no longer built.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('legal-identity-regime')),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We are below the limit for small businesses').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('legal-identity-association-regime')),
        findsOneWidget);
  });

  testWidgets('#919 — a COMPANY on the exempt scheme is not lectured: the '
      'small-business scheme is exactly right for one', (tester) async {
    await pumpIdentity(tester);
    await tester.tap(find.byKey(const ValueKey('legal-identity-regime')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('We are below the limit for small businesses').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('legal-identity-association-regime')),
        findsNothing);
  });

  testWidgets('a plain member cannot reach the screen at all', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember =
        workspace.myMember.copyWith(isOwner: false, isAdmin: false);
    await pumpIdentity(tester, workspace: workspace);

    expect(find.byKey(const ValueKey('legal-identity-save')), findsNothing);
  });

  group('#4657 the fields of the regime and of the country', () {
    Future<void> open(WidgetTester tester, {String regime = 'vat_registered', String country = 'FR', String reason = ''}) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.workspaces[0] = workspace.workspaces[0].copyWith(
        vatRegime: regime,
        countryCode: country,
        taxExemptionReason: reason,
      );
      await pumpIdentity(tester, workspace: workspace);
    }

    bool has(String key) => find.byKey(ValueKey(key)).evaluate().isNotEmpty;

    testWidgets('a business that charges VAT is not asked why it charges none; another reads its legal text', (tester) async {
      await open(tester, reason: 'Article 261 du CGI');
      expect(has('legal-identity-reason'), isFalse);
      expect(has('legal-identity-legal-text'), isFalse);
      await open(tester, regime: 'exempt');
      expect(has('legal-identity-legal-text'), isTrue);
      expect(has('legal-identity-reason'), isFalse);
      await open(tester, regime: 'exempt', reason: 'Article 261 du CGI');
      expect(has('legal-identity-reason'), isTrue);
    });

    testWidgets('the answer "We charge VAT" clears a stored reason', (tester) async {
      await open(tester, regime: 'exempt', reason: 'Article 261 du CGI');
      await tester.tap(find.byKey(const ValueKey('legal-identity-regime-vat_registered')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('legal-identity-regime-exempt')));
      await tester.pump();
      expect(has('legal-identity-reason'), isFalse);
      expect(has('legal-identity-legal-text'), isTrue);
    });

    testWidgets('a German business does not see the French payment lines; a French one does', (tester) async {
      await open(tester, country: 'DE');
      for (final key in const ['legal-identity-late-penalty', 'legal-identity-recovery', 'legal-identity-escompte']) {
        expect(has(key), isFalse, reason: key);
      }
      expect(has('legal-identity-payment-terms'), isTrue);
      await open(tester);
      for (final key in const ['legal-identity-late-penalty', 'legal-identity-recovery', 'legal-identity-escompte']) {
        expect(has(key), isTrue, reason: key);
      }
    });

    testWidgets('the address has one help symbol, and the postal code its own line on a phone', (tester) async {
      await pumpIdentity(tester, size: const Size(390, 1600));
      final address = find.byKey(const ValueKey('legal-identity-section-address'));
      expect(find.descendant(of: address, matching: find.byType(HelpDot)), findsOneWidget);
      final postal = tester.getRect(find.byKey(const ValueKey('legal-identity-postal-code')));
      final city = tester.getRect(find.byKey(const ValueKey('legal-identity-city')));
      expect(postal.width, greaterThan(300), reason: 'a postal code of any country is read whole');
      expect(city.top, greaterThan(postal.bottom));
    });
  });
}
