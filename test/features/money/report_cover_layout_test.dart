// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The cover sheets of the badges and of the space codes print from their bands only. The designer offers no layout for
// them, a file that brings one is refused with the reason, and one that is stored already stays and prints nothing.
import 'dart:convert';

import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/presentation/report_design_actions.dart' show reportDesignErrorText;
import 'package:deskilo/features/money/presentation/report_layout_design_actions.dart' show ReportLayoutDropZone;
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show WorkspaceFeature;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _covers = ['badges', 'space_codes'];
const _layout = '<report-layout><body><text>Stored</text></body></report-layout>';

/// The kind [id] names.
ReportKind _kind(String id) => reportKindById(id)!;

/// Answers a refusal for the reason that the document takes no layout.
final Matcher _refused =
    throwsA(isA<ReportDesignException>().having((e) => e.error, 'error', ReportDesignError.takesNoLayout));

void main() {
  test('every document takes a layout, the two covers do not', () {
    expect([
      for (final kind in reportKinds(reminderLevels: 2))
        if (!kind.takesLayout) kind.id,
    ], _covers);
  });

  for (final id in _covers) {
    test('a layout file for $id is refused before its layout is read', () {
      final file = buildReportLayoutFile(
          kind: _kind(id),
          language: '',
          workspaceName: 'Test Space',
          layoutXml: _layout,
          exportedAt: DateTime.utc(2026, 12, 24));
      expect(() => parseReportLayoutFile(file, sample: const {}, expectedKind: _kind(id)), _refused);
    });

    test('a design file for $id that holds a layout is refused, one without is read', () {
      final file = buildReportDesignFile(
          kind: _kind(id),
          language: '',
          workspaceName: 'Test Space',
          bands: const ReportBands(header: '# Cover'),
          exportedAt: DateTime.utc(2026, 12, 24));
      expect(parseReportDesignFile(file, expectedKind: _kind(id)).bands.header, '# Cover');
      final json = jsonDecode(file) as Map<String, dynamic>;
      (json['design'] as Map<String, dynamic>)['layout'] = _layout;
      expect(() => parseReportDesignFile(jsonEncode(json), expectedKind: _kind(id)), _refused);
    });

    test('a layout that is stored for $id does not print', () {
      final design = printedDesignOf(
        InvoicePdfTemplate(layouts: {id: _layout}),
        id,
        language: '',
        features: WorkspaceFeature.values.toSet(),
        countryCode: 'FR',
        l10n: englishL10n,
      );
      expect(design, isA<BandDesign>());
    });
  }

  test('the refusal is a sentence of its own in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect({for (final error in ReportDesignError.values) reportDesignErrorText(l10n, error)},
          hasLength(ReportDesignError.values.length),
          reason: '$locale');
    }
  });

  testWidgets('the designer offers a layout for the invoice and none for a cover, and keeps a stored one', (tester) async {
    final money = await seededMoney()
      ..pdfTemplate = const InvoicePdfTemplate(layouts: {'badges': _layout});
    await pumpInvoices(tester,
        money: money, workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'reportLayouts': true}));
    await openEditor(tester);
    expect(find.byType(ReportLayoutDropZone, skipOffstage: false), findsOneWidget);
    for (final id in _covers) {
      final chip = find.byKey(ValueKey('invoice-template-doc-$id'), skipOffstage: false);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.byType(ReportLayoutDropZone, skipOffstage: false), findsNothing, reason: id);
    }
    final save = find.byKey(const ValueKey('invoice-template-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(money.pdfTemplate.layouts, {'badges': _layout});
  });
}
