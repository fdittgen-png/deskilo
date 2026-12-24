// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A layout the app ships is one a person may export, change and import: it passes the strict reader as their own must.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_till_layouts.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expects that [xml] passes the strict reader, filled with the full sample and with nothing.
void _passes(String xml, String what) {
  for (final (data, filled) in [(sampleReportData(englishL10n), 'the sample'), (const <String, Object?>{}, 'nothing')]) {
    expect(() => renderLayoutDocument(xml, data, strict: true), returnsNormally, reason: '$what with $filled');
  }
}

void main() {
  test('every letter passes the strict reader, whatever the side of the window', () {
    var letters = 0;
    for (final kind in reportKinds(reminderLevels: 3)) {
      for (final country in ['FR', 'DE']) {
        for (final l10n in [englishL10n, AppLocalizationsDe()]) {
          final xml = resolveLayoutXmlFor(
            template: InvoicePdfTemplate.empty,
            kindId: kind.id,
            letterStandard: true,
            l10n: l10n,
            countryCode: country,
          );
          if (xml == null) continue;
          letters++;
          _passes(xml, '${kind.id} in $country');
        }
      }
      if (isPersonFacingKind(kind.id)) _passes(defaultLetterLayoutXml(kind.id, const LetterStrings()), kind.id);
    }
    expect(letters, greaterThan(40));
  });

  test('every layout of the till passes the strict reader on each of its papers', () {
    for (final id in ['till_receipt', 'till_day_report']) {
      final kind = reportKindById(id)!;
      for (final paper in kind.papers) {
        _passes(defaultTillLayoutXml(id, paper: paper), '$id on ${paper.wire}');
      }
    }
  });

  test('the strict reader refuses what printing passes over', () {
    const xml = '<report-layout><body><text colour="red">{{ number }}</text></body></report-layout>';
    expect(() => renderLayoutDocument(xml, const {}), returnsNormally);
    expect(() => renderLayoutDocument(xml, const {}, strict: true),
        throwsA(isA<LayoutException>().having((e) => e.detail, 'detail', contains('@colour'))));
  });
}
