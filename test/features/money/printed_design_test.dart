// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one answer to "which design prints": the business's layout, its bands,
// the standard letter, the shipped bands. Asked for every kind of document,
// with and without each of the four, in the base language and in one that has
// designs of its own.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// A layout and bands that tell for which kind and language they were made.
String _layoutOf(String id, String made) => '<report-layout><body><text>$id $made</text></body></report-layout>';
ReportBands _bandsFor(String id, String made) => ReportBands(body: 'bands of $id $made');

/// A template with a layout and bands for [kinds], each where it is asked for.
InvoicePdfTemplate _designed(Iterable<ReportKind> kinds, String made, {required bool layout, required bool bands}) {
  final ids = [for (final kind in kinds) kind.id];
  ReportBands of(String id) => bands && ids.contains(id) ? _bandsFor(id, made) : ReportBands.empty;
  return InvoicePdfTemplate(
    body: of('invoice').body,
    proforma: of('proforma'),
    statement: of('statement'),
    reminders: [for (var level = 1; level <= kMaxReminderLevels; level++) of('r$level')],
    extraDocs: {
      for (final kind in kinds)
        if (kind.slot case ReportDocSlot(:final key)) key: of(kind.id),
    },
    layouts: {if (layout) for (final id in ids) id: _layoutOf(id, made)},
  );
}

/// The features with the layouts and the standard letter on or off.
Set<WorkspaceFeature> _features({bool layouts = true, bool standard = false}) => {
  WorkspaceFeature.invoicePdfTemplate,
  if (layouts) WorkspaceFeature.reportLayouts,
  if (standard) WorkspaceFeature.letterStandard,
};

/// The design that prints [id], in short: what it is, whose, and what it says.
({String what, bool own}) _answer(
  InvoicePdfTemplate template,
  String id, {
  String language = 'en',
  Set<WorkspaceFeature>? features,
}) => _said(printedDesignOf(template, id, language: language, features: features ?? _features(),
    countryCode: 'FR', l10n: englishL10n));

/// [design] in short.
({String what, bool own}) _said(PrintedDesign design) => switch (design) {
  LayoutDesign(:final xml, :final own) => (what: own ? xml : 'standard', own: own),
  BandDesign(:final bands, :final own) => (what: own ? bands.body : 'shipped', own: own),
};

void main() {
  final kinds = reportKinds(reminderLevels: kMaxReminderLevels);

  test('every kind, with and without each of the four, in both languages', () {
    var asked = 0;
    for (final kind in kinds) {
      final id = kind.id;
      // A till document is always shipped as a layout, with or without the standard letter.
      final till = const {'till_receipt', 'till_day_report'}.contains(id);
      for (final layout in [true, false]) {
        for (final bands in [true, false]) {
          for (final standard in [true, false]) {
            for (final layouts in [true, false]) {
              final byLayout = layout && layouts && kind.takesLayout;
              String expected(String made) => byLayout
                  ? _layoutOf(id, made)
                  : bands
                  ? _bandsFor(id, made).body
                  : layouts && (till || (standard && isPersonFacingKind(id)))
                  ? 'standard'
                  : 'shipped';
              final features = _features(layouts: layouts, standard: standard);
              final base = _designed([kind], 'base', layout: layout, bands: bands);
              final reason = '$id layout:$layout bands:$bands standard:$standard layouts:$layouts';
              final own = byLayout || bands;
              expect(_answer(base, id, features: features), (what: expected('base'), own: own), reason: reason);
              expect(_answer(base, id, language: 'fr', features: features), (what: expected('base'), own: own),
                  reason: 'a language without designs of its own: $reason');
              final french = InvoicePdfTemplate(translations: {
                'fr': _designed([kind], 'fr', layout: layout, bands: bands),
              });
              expect(_answer(french, id, language: 'fr', features: features), (what: expected('fr'), own: own),
                  reason: 'its own language: $reason');
              asked++;
            }
          }
        }
      }
    }
    expect(asked, kinds.length * 16);
  });

  test('bands of a language stand before the layout of the base', () {
    for (final kind in kinds.where((kind) => kind.takesLayout)) {
      final template = InvoicePdfTemplate(
        layouts: {kind.id: _layoutOf(kind.id, 'base')},
        translations: {'fr': _designed([kind], 'fr', layout: false, bands: true)},
      );
      expect(_answer(template, kind.id, language: 'fr').what, _bandsFor(kind.id, 'fr').body, reason: kind.id);
      expect(_answer(template, kind.id).what, _layoutOf(kind.id, 'base'), reason: kind.id);
    }
  });

  test('behind each design stand the bands of the document, and behind own bands the shipped ones', () {
    for (final kind in kinds.where((kind) => kind.takesLayout)) {
      final shipped = defaultBandsForDoc(kind.id, englishL10n);
      for (final bands in [true, false]) {
        final design = printedDesignOf(_designed([kind], 'base', layout: true, bands: bands), kind.id,
            language: 'en', features: _features(), countryCode: 'FR', l10n: englishL10n);
        expect(design, isA<LayoutDesign>());
        expect(design.onBands.own, bands, reason: kind.id);
        expect(design.onBands.bands.body, bands ? _bandsFor(kind.id, 'base').body : shipped.body, reason: kind.id);
        expect(design.onBands.shipped.body, shipped.body, reason: kind.id);
      }
    }
  });

  test('a proforma: its layout, its bands, then the invoice\'s design in the same order', () {
    final proforma = kinds.where((kind) => kind.id == 'proforma');
    final invoice = kinds.where((kind) => kind.id == 'invoice');
    final layouts = {'invoice': _layoutOf('invoice', 'base')};
    final both = _designed([...proforma, ...invoice], 'base', layout: true, bands: true);
    expect(_answer(both, 'proforma').what, _layoutOf('proforma', 'base'));
    final itsBands = InvoicePdfTemplate(layouts: layouts, proforma: _bandsFor('proforma', 'base'));
    expect(_answer(itsBands, 'proforma').what, 'bands of proforma base');
    final borrowed = InvoicePdfTemplate(layouts: layouts, body: 'bands of invoice base');
    expect(_answer(borrowed, 'proforma'), (what: _layoutOf('invoice', 'base'), own: true));
    const bands = InvoicePdfTemplate(body: 'bands of invoice base');
    expect(_answer(bands, 'proforma', features: _features(standard: true)), (what: 'bands of invoice base', own: true));
    expect(_answer(InvoicePdfTemplate.empty, 'proforma', features: _features(standard: true)).what, 'standard');
    expect(_answer(InvoicePdfTemplate.empty, 'proforma').what, 'shipped');
  });

  test('an invoice with the pages of regrouped invoices prints bands', () {
    final invoice = Invoice(id: 'i1', workspaceId: 'ws-1', memberId: 'm1', number: 'INV-1',
        issuedAt: DateTime(2026, 7, 31), title: '2026-07', lines: const [], totalCents: 0, currency: 'EUR',
        memberName: 'Ana', memberAddress: '', workspaceName: 'Test Space', workspaceAddress: '', issuerName: 'Flo', signature: '');
    String printed(InvoicePdfTemplate template, List<Invoice> annexes) => _said(invoiceDesignOf(
      invoice,
      InvoicePdfFileOptions(reference: ActiveTaxReference.current, template: template, annexInvoices: [
        for (final annex in annexes)
          (invoice: annex, options: InvoicePdfFileOptions(reference: ActiveTaxReference.current, template: template)),
      ]),
      language: 'en', features: _features(standard: true), l10n: englishL10n)).what;
    final own = _designed(kinds, 'base', layout: true, bands: true);
    expect(printed(own, const []), _layoutOf('invoice', 'base'));
    expect(printed(own, [invoice]), 'bands of invoice base');
    expect(printed(InvoicePdfTemplate.empty, const []), 'standard');
    expect(printed(InvoicePdfTemplate.empty, [invoice]), 'shipped');
  });
}
