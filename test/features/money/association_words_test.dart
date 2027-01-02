// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the law of France says to an association and to everybody else: its own sentence on invoices from the day the row
// begins, the article for public bodies and the one for small businesses kept apart, the examples under the rates, the years
// a voucher is kept, and the guide that sets "Association" by itself.
import 'package:deskilo/app/routes/setup_grow_pages.dart';
import 'package:deskilo/core/vat/retention.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/vat_catalogue.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import '../../helpers/test_workspace_context.dart';

const _forAssociations = 'Exonération de TVA, art. 261, 7-1° du CGI';
const _forPublicBodies = 'TVA non applicable — opération hors champ (art. 256 B du CGI).';
const _forSmallBusinesses = 'TVA non applicable, art. 293 B du CGI';

/// Why an invoice of a French seller of [kind] under [regime], issued on [day], says it has no VAT.
Object? _reason({required String kind, required String day, String regime = 'not_subject'}) => statutoryMentionData(
  (
    workspace: null,
    seller: InvoiceParty(country: 'FR', vatRegime: regime),
    buyer: null,
    reverseCharged: false,
    counterpartyCategory: '',
    rateExemptionReasons: const [],
    frozen: LegalClauseSnapshot.fromJson({'seller_kind': kind}),
    flatRate: '',
  ),
  reference: ActiveTaxReference.current,
  asOf: day,
)['exemption_reason'];

/// A French business outside the scope of VAT, its stored legal facts being [legal].
FakeWorkspaceRepository _french([Map<String, dynamic> legal = const {}]) {
  final repo = FakeWorkspaceRepository.withWorkspace(countryCode: 'FR');
  repo.workspaces[0] = repo.workspaces.first.copyWith(vatRegime: 'not_subject', legalId: '123456782', invoiceLegal: legal);
  return repo;
}

/// Opens the legal step of the guide for a business of [kind].
Future<void> _open(WidgetTester tester, FakeWorkspaceRepository repo, String kind) async {
  await pumpApp(
    tester,
    const SetupStepScreen(stepId: 'legal_identity', growPages: setupGrowPages),
    size: const Size(1440, 900),
    overrides: replacingOverrides([...standardTestOverrides(workspace: repo), testReadyWorkspaceContext()], [
      businessProfileProvider.overrideWith((ref) async => BusinessProfile(kind: kind)),
    ]),
  );
  await tester.pumpAndSettle();
}

/// Saves the step.
Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('setup-legal-save')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('setup-legal-save')));
  await tester.pumpAndSettle();
}

void main() {
  final en = AppLocalizationsEn();

  group('the sentence on an invoice without VAT', () {
    test('an association has one of its own from the day the row begins', () {
      expect(_reason(kind: 'association', day: '2027-01-15'), _forAssociations);
    });

    test('an invoice issued before keeps the sentence it was printed with', () {
      expect(_reason(kind: 'association', day: '2027-01-14'), _forPublicBodies);
      expect(_reason(kind: 'association', day: '2026-11-30'), _forPublicBodies);
    });

    test('any other seller outside the scope of VAT keeps the article for public bodies', () {
      expect(_reason(kind: '', day: '2027-01-15'), _forPublicBodies);
    });

    test('an association that chose the small-business scheme says so', () {
      expect(_reason(kind: 'association', day: '2027-01-15', regime: 'exempt'), _forSmallBusinesses);
    });
  });

  test('the articles for public bodies and for small businesses stand in one row each', () {
    final rows = ActiveTaxReference.current.rows.where((r) => r.country == 'FR' && {TaxDomain.mention, TaxDomain.groupExample}.contains(r.domain));
    List<String> naming(String article) => [for (final r in rows) if ('${r.value.toJson()}'.contains(article)) r.key];
    expect(naming('256 B'), ['not_subject']);
    expect(naming('293 B'), ['exempt']);
  });

  test('the example under the standard rate names no drink of another rate, and the usual rate has its French name', () {
    final examples = {for (final e in vatGroupExamples('FR')) e.group.wire: e.example};
    expect(examples['standard'], 'Prestations, boissons alcoolisées');
    expect(examples['reduced'], contains('boissons sans alcool à emporter'));
    expect(examples['not_subject'], 'Association à but non lucratif (art. 261, 7-1° du CGI)');
    expect(vatCatalogueFor('FR').first.label, 'Taux normal 20 %');
  });

  test('a voucher is kept ten years in France and an invoice as long, and the source says ten', () {
    final set = ActiveTaxReference.current;
    for (final what in ['voucher', 'invoice', 'books']) {
      final row = set.retentionRowOf('FR', what)!;
      expect((row.value as RetentionValue).years, 10, reason: what);
      expect(row.source, contains('10 years'), reason: what);
      expect(row.confirmed, isFalse, reason: 'no accountant has confirmed it');
    }
    expect(set.retentionOf('FR', 'correspondence')!.years, 6);
    expect(set.retentionOf('DE', 'voucher')!.years, 8, reason: 'only France is touched');
  });

  group('the guide', () {
    testWidgets('sets Association for a business of that kind: its example and what an invoice freezes', (tester) async {
      final repo = _french();
      await _open(tester, repo, 'association');
      expect(find.text(en.invoiceLegalRegistrationHintAssociation), findsOneWidget);
      await _save(tester);
      expect(repo.workspaces.first.invoiceLegal['seller_kind'], 'association');
    });

    testWidgets('leaves any other business a company', (tester) async {
      final repo = _french();
      await _open(tester, repo, 'freelancer');
      expect(find.text(en.invoiceLegalRegistrationHintAssociation), findsNothing);
      await _save(tester);
      expect(repo.workspaces.first.invoiceLegal['seller_kind'] ?? '', '');
    });

    testWidgets('knows an association by its legal form, whatever its kind', (tester) async {
      final repo = _french({'legal_form': 'Association loi 1901', 'legal_form_code': 'association'});
      await _open(tester, repo, 'coworking');
      expect(find.text(en.invoiceLegalRegistrationHintAssociation), findsOneWidget);
    });

    testWidgets('and a company by its legal form', (tester) async {
      final repo = _french({'legal_form': 'SARL', 'legal_form_code': 'sarl'});
      await _open(tester, repo, 'association');
      expect(find.text(en.invoiceLegalRegistrationHintAssociation), findsNothing);
    });
  });
}
