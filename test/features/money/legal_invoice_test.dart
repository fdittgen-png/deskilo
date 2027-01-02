// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Legal-valid invoices (#480): the InvoiceLegal mentions, the statutory
// defaults, the new report variables (seller identity, client address,
// line qty/unit price/VAT rate) and the four presets every document
// ships. The reference: the French mandatory-mention list (coordonnées
// complètes du vendeur, N° TVA, détail des lignes, totaux par taux,
// modalités de règlement, mentions particulières).

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_preset_style.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/installed_reference_shims.dart';
import 'clause_rules_support.dart';


Workspace _workspace(Map<String, dynamic> invoiceLegal) => Workspace(
      id: 'ws-1',
      name: 'Espace Pézenas',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: 'CODE123456',
      invoiceLegal: invoiceLegal,
    );

void main() {
  group('InvoiceLegal (#480)', () {
    test('round-trips json; absent keys read as empty', () {
      expect(InvoiceLegal.fromJson(const {}), const InvoiceLegal());
      const legal = InvoiceLegal(
        legalForm: 'SARL au capital de 7 500 €',
        registration: 'RCS Saint-Brieuc 680 357 910',
        paymentTerms: 'Règlement à réception',
        latePenalty: '3× taux légal',
        recoveryIndemnity: '40 €',
        escompte: 'Aucun escompte',
        insurance: 'Assurance Pro, France métropolitaine',
        specialMentions: 'TVA non applicable, art. 293 B du CGI',
      );
      expect(InvoiceLegal.fromJson(legal.toJson()), legal);
    });

  });

  group('every document ships professional and legacy presets (#480)', () {
    for (final doc in ['invoice', 'proforma', 'statement', 'r1', 'r2']) {
      test(doc, () {
        final presets = presetsForDoc(doc, englishL10n);
        expect(presets.map((p) => p.id),
            ['professional', 'classic', 'simple', 'verbose', 'formal']);
        // The first preset IS the default the uncustomized doc renders.
        expect(presets.first.bands.header,
            defaultBandsForDoc(doc, englishL10n).header);
      });
    }
  });

  // #2356 — the gate (0409) opens for every member state: each has its
  // statutory mentions and a payment-clause profile here; the zero
  // category, the currency rule and a real create_invoice run per country
  // are pgTAP 170.
  group('every EU member state issues with its mentions and clauses (#2356)', () {
    const owner = PaymentTerms(
      paymentTerms: 'Payment within 30 days.',
      latePenalty: 'Late interest at the statutory rate.',
      recoveryIndemnity: 'Fixed recovery indemnity: €40.',
    );
    for (final country in euMemberStates.difference(nationalChannelRequired)) {
      test(country, () {
        LegalClauseSnapshot snap(CustomerCapacity capacity) =>
            LegalClauseSnapshot(
              sellerCountry: country,
              buyerCapacity: capacity,
              clauses: owner,
            );
        final business =
            qualifyClauses(snap(CustomerCapacity.business), const ReportStrings(), reference: ActiveTaxReference.current);
        expect(business.profile, isNot(LegalProfile.unsupported));
        expect(business.deficiencies, isNot(contains('profile_unsupported')));
        // Directive 2011/7/EU: the indemnity is a business debtor's.
        expect(business.recoveryIndemnity.text, isNotEmpty);
        final consumer =
            qualifyClauses(snap(CustomerCapacity.consumer), const ReportStrings(), reference: ActiveTaxReference.current);
        expect(consumer.recoveryIndemnity.text, isEmpty);
        // The statutory mentions: the small-business exemption, outside
        // the scope, and the reverse charge (art. 226(11) and (11a)).
        expect(defaultExemptionMention(country, VatRegime.exempt, reference: ActiveTaxReference.current), isNotEmpty);
        expect(defaultExemptionMention(country, VatRegime.notSubject, reference: ActiveTaxReference.current), isNotEmpty);
        expect(defaultExemptionMention(country, VatRegime.vatRegistered, reference: ActiveTaxReference.current), isEmpty);
        expect(reverseChargeMention(country, reference: ActiveTaxReference.current, rules: installedNationalInvoiceRules), contains('196'));
      });
    }
    test('outside the Union, and where a national e-invoicing channel is '
        'still missing (#2358), nothing is automatic', () {
      for (final country in ['NO', 'JP', ...nationalChannelRequired]) {
        expect(
          legalProfileOf(LegalClauseSnapshot(
            sellerCountry: country,
            buyerCapacity: CustomerCapacity.business,
          ), reference: ActiveTaxReference.current),
          LegalProfile.unsupported,
          reason: country,
        );
      }
    });
  });

  // #2359 — the United Kingdom is not in the Union but issues: its own
  // profile, the owner's own wording, the €40 indemnity of the Directive
  // never invented (the Act's fixed sums are GBP 40, 70 and 100).
  // #2360 — Switzerland the same: its own profile, no Directive default.
  test('a Swiss seller has its own profile and no default clause (#2360)', () {
    for (final capacity in [CustomerCapacity.business, CustomerCapacity.consumer]) {
      final snap = LegalClauseSnapshot(
        sellerCountry: 'CH',
        buyerCapacity: capacity,
        clauses: const PaymentTerms(recoveryIndemnity: 'CHF 40'),
      );
      expect(
        legalProfileOf(snap, reference: ActiveTaxReference.current),
        capacity == CustomerCapacity.business
            ? LegalProfile.chBusiness
            : LegalProfile.chConsumer,
      );
      final q = qualifyClauses(snap, const ReportStrings(), reference: ActiveTaxReference.current);
      expect(q.latePenalty.text, isEmpty);
      expect(
        q.recoveryIndemnity.text,
        capacity == CustomerCapacity.business ? 'CHF 40' : isEmpty,
      );
    }
  });

  test('a UK seller has its own profile and no default clause (#2359)', () {
    for (final capacity in [CustomerCapacity.business, CustomerCapacity.consumer]) {
      final snap = LegalClauseSnapshot(
        sellerCountry: 'GB',
        buyerCapacity: capacity,
        clauses: const PaymentTerms(recoveryIndemnity: 'GBP 40 fixed sum'),
      );
      expect(
        legalProfileOf(snap, reference: ActiveTaxReference.current),
        capacity == CustomerCapacity.business
            ? LegalProfile.gbBusiness
            : LegalProfile.gbConsumer,
      );
      final q = qualifyClauses(snap, const ReportStrings(), reference: ActiveTaxReference.current);
      expect(q.latePenalty.text, isEmpty);
      expect(
        q.recoveryIndemnity.text,
        capacity == CustomerCapacity.business ? 'GBP 40 fixed sum' : isEmpty,
      );
    }
  });

  group('the shipped invoice presets are legally complete (#480)', () {
    final data = sampleReportData(englishL10n);

    for (final id in [for (final s in ReportPresetStyle.values) s.name]) {
      test('preset $id carries the mandatory mentions', () {
        final bands = presetsForDoc('invoice', englishL10n)
            .firstWhere((p) => p.id == id)
            .bands;
        final report = renderReportBands(bands: bands, data: data);
        expect(report, isNotNull);
        final text = [
          ...report!.header,
          ...report.body,
          ...report.footer,
        ].map(blockText).join('\n');
        // Seller identity: name, legal form & capital, register, VAT no.
        expect(text, contains('Coworking Demo'));
        expect(text, contains('SARL au capital de 7 500 €'));
        expect(text, contains('RCS Demo City 123 456 789'));
        expect(text, contains('FR 39 680 357 910'));
        // Client name + address.
        expect(text, contains('Alex Sample'));
        // #886 — the sample client prints as the postal block: one
        // element per line, the locality in capitals.
        expect(text, contains('3 Avenue de la Liberté'));
        expect(text, contains('35000 RENNES'));
        // Number and date.
        expect(text, contains('INV-2026-0042'));
        expect(text, contains('2026-07-31'));
        // Per-rate VAT recap + total HT / total TVA / TTC.
        expect(text, contains('20 %'));
        expect(text, contains('120,83 €'));
        expect(text, contains('24,17 €'));
        expect(text, contains('145,00 €'));
        // The four statutory payment clauses.
        expect(text, contains('Payment on receipt.'));
        expect(text, contains('No discount for early payment.'));
        expect(text, contains('three times the statutory interest rate'));
        expect(text, contains('recovery indemnity'));
      });
    }

    test('the verbose preset details unit price, qty and per-line net '
        'as table columns (#482)', () {
      final bands = presetsForDoc('invoice', englishL10n)
          .firstWhere((p) => p.id == 'verbose')
          .bands;
      final report = renderReportBands(bands: bands, data: data)!;
      final text =
          [...report.header, ...report.body].map(blockText).join('\n');
      expect(text, contains('Unit price excl. VAT | Qty'));
      expect(text, contains('100,00 € | 1 | 100,00 € | 20 % | 120,00 €'));
    });

    test('optional mentions stay OFF the document until declared', () {
      final report = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: {...data, 'insurance': '', 'special_mentions': ''},
      )!;
      final text = report.footer.map(blockText).join('\n');
      expect(text, isNot(contains('Assurance')));
      // …and ON it when they are.
      final withInsurance = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: {
          ...data,
          'insurance':
              'Assurance décennale — Assurance Pro, France métropolitaine',
        },
      )!;
      expect(withInsurance.footer.map(blockText).join('\n'),
          contains('Assurance décennale'));
    });

    test('the exemption reason replaces the VAT recap for a franchise '
        'workspace (art. 293 B)', () {
      final report = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: {
          ...data,
          'has_vat': false,
          'vat': const [],
          'exemption_reason': 'TVA non applicable, art. 293 B du CGI',
        },
      )!;
      final text = [...report.body].map(blockText).join('\n');
      expect(text, contains('TVA non applicable, art. 293 B du CGI'));
      expect(text, isNot(contains('24,17')));
    });
  });

  group('the facture layout (#482)', () {
    test('the ::: / ||| markup parses into side-by-side columns', () {
      final blocks = parseReportMarkup('''
:::
Seller SA
> 1 rue du Port
|||
Client SARL
> 2 avenue de la Gare
:::''');
      final columns = (blocks.single as ReportColumns).columns;
      expect(columns, hasLength(2));
      expect((columns[0][0] as ReportText).text, 'Seller SA');
      expect((columns[1][0] as ReportText).text, 'Client SARL');
    });

    test('an empty first column pushes the totals block right', () {
      final blocks = parseReportMarkup('''
:::
|||
= Total | 100 €
:::''');
      final columns = (blocks.single as ReportColumns).columns;
      expect(columns[0], isEmpty);
      expect((columns[1].single as ReportTableRow).bold, isTrue);
    });

    test('an unclosed fence still parses — the rest becomes one column',
        () {
      final blocks = parseReportMarkup(':::\nleft\n|||\nright');
      final columns = (blocks.single as ReportColumns).columns;
      expect(columns, hasLength(2));
    });

    test('the default invoice follows the reference structure: '
        'letterhead, title|client row, line table before tax, '
        'right-aligned totals', () {
      final report = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: sampleReportData(englishL10n),
      )!;
      // The letterhead stands alone in the header; the paper and its
      // customer are the first lines of the body.
      expect(report.header.whereType<ReportColumns>(), isEmpty);
      final columns = report.body.whereType<ReportColumns>().toList();
      expect(columns, hasLength(2));
      // The client box carries the client's own identifiers (B2B).
      final clientBox =
          columns.first.columns[1].map(blockText).join('\n');
      expect(clientBox, contains('Alex Sample'));
      expect(clientBox, contains('FR 79 849 149 108'));
      // Body: the line table header names the statutory columns…
      final tableHeader = report.body
          .whereType<ReportTableRow>()
          .firstWhere((r) => r.bold);
      expect(tableHeader.cells,
          ['Description', 'Qty', 'Unit price excl. VAT', 'VAT', 'Total excl. VAT']);
      // …and the totals sit in a right-pushed column group.
      final totals = columns.last;
      expect(totals.columns.first, isEmpty);
      expect(totals.columns.last.map(blockText).join('\n'),
          contains('145,00 €'));
    });
  });

  group('association invoicing (#484)', () {
    test('a French workspace whose customers are businesses gets the four '
        'statutory clause defaults (#1916: capacity, not seller kind)', () {
      final data = legalMentionData(const ReportStrings(),
          _workspace(const {'customer_capacity': 'business'}), reference: ActiveTaxReference.current);
      expect(data['payment_terms'], 'Payment on receipt.');
      expect(data['late_penalty'], isNot(''));
      expect(data['recovery_indemnity'], isNot(''));
      expect(data['escompte'], isNot(''));
    });

    test('an association suppresses the B2B-only clause defaults — '
        'payment terms stay, explicit text still prints', () {
      final data = legalMentionData(
        const ReportStrings(), _workspace(const {'seller_kind': 'association'}), reference: ActiveTaxReference.current);
      expect(data['payment_terms'], 'Payment on receipt.');
      expect(data['late_penalty'], '');
      expect(data['recovery_indemnity'], '');
      expect(data['escompte'], '');

      final explicit = legalMentionData(
        const ReportStrings(),
          _workspace(const {
            'seller_kind': 'association',
            'late_penalty': 'Pénalités selon nos CGV',
          }), reference: ActiveTaxReference.current);
      expect(explicit['late_penalty'], 'Pénalités selon nos CGV');
    });

    test('suppressed clauses VANISH from the rendered document — no '
        'empty bullet lines', () {
      final association = legalMentionData(
        const ReportStrings(), _workspace(const {'seller_kind': 'association'}), reference: ActiveTaxReference.current);
      final report = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: {...sampleReportData(englishL10n), ...association},
      )!;
      final footer = report.footer.map(blockText).join('\n');
      expect(footer, contains('Payment on receipt.'));
      expect(footer, isNot(contains('recovery')));
      expect(footer, isNot(contains('statutory interest')));
      // The reminder letter drops them too.
      final letter = renderReportBands(
        bands: defaultBandsForDoc('r1', englishL10n),
        data: {...sampleReportData(englishL10n), ...association},
      )!;
      final letterText = [
        ...letter.header,
        ...letter.body,
        ...letter.footer,
      ].map(blockText).join('\n');
      expect(letterText, isNot(contains('statutory interest')));
    });

    test('the association exemption mention prints on the document '
        '(art. 261, 7-1° CGI)', () {
      final report = renderReportBands(
        bands: defaultBandsForDoc('invoice', englishL10n),
        data: {
          ...sampleReportData(englishL10n),
          'has_vat': false,
          'vat': const [],
          'exemption_reason':
              'Exonération de TVA, art. 261, 7-1° du CGI',
        },
      )!;
      expect(report.body.map(blockText).join('\n'),
          contains('art. 261, 7-1°'));
    });

  });

  test('reminder letters cite the statutory late-payment clauses (#480)',
      () {
    for (final id in [for (final s in ReportPresetStyle.values) s.name]) {
      final bands =
          presetsForDoc('r2', englishL10n).firstWhere((p) => p.id == id).bands;
      final report =
          renderReportBands(bands: bands, data: sampleReportData(englishL10n))!;
      final text = [
        ...report.header,
        ...report.body,
        ...report.footer,
      ].map(blockText).join('\n');
      expect(text, contains('three times the statutory interest rate'),
          reason: 'preset $id');
      expect(text, contains('recovery indemnity'), reason: 'preset $id');
    }
  });
}

/// Flattens any block to its visible text.
String blockText(ReportBlock block) => switch (block) {
      ReportHeading(:final text) => text,
      ReportSubheading(:final text) => text,
      ReportText(:final text) => text,
      ReportMuted(:final text) => text,
      ReportTableRow(:final cells) => cells.join(' | '),
      ReportImage(:final name) => '[image:$name]',
      ReportColumns(:final columns) => [
          for (final column in columns) column.map(blockText).join('\n'),
        ].join('\n'),
      ReportDivider() => '',
      ReportSpacer() => '',
    };
