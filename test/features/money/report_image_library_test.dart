// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Workspace images remain reusable after upload, refresh cached replacements,
// and embed in both banded and positioned PDFs.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_image_failure.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/presentation/widgets/report_image_picker.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGMAAQAABQABDQottAAAAABJRU5ErkJggg==',
);

/// A small JPEG made here: within print size, so it is stored as it is.
final _jpeg = img.encodeJpg(img.Image(width: 8, height: 8), quality: 80);

class _Images extends DemoMoney {
  String? workspace;
  String? type;
  int reads = 0;

  /// Whether the server refuses the person's upload.
  bool refused = false;

  @override
  DemoReportTemplates get reportTemplates => _reportTemplates;
  late final _reportTemplates = _ImagesReportTemplates(this);
}

class _ImagesReportTemplates extends DemoReportTemplates {
  _ImagesReportTemplates(this._o) : super(_o);
  final _Images _o;

  @override
  Future<void> uploadReportImage(
    String workspaceId, {
    required String name,
    required List<int> bytes,
    required String contentType,
  }) async {
    if (_o.refused) throw ReportImageFailure(ReportImageFailureKind.forbidden, name);
    _o.workspace = workspaceId;
    _o.type = contentType;
    await super.uploadReportImage(
      workspaceId,
      name: name,
      bytes: bytes,
      contentType: contentType,
    );
  }

  @override
  Future<Uint8List?> fetchReportImage(String workspaceId, String name) {
    _o.reads++;
    return super.fetchReportImage(workspaceId, name);
  }
}

void main() {
  test(
    'a shared library picture embeds in bands and positioned reports',
    () async {
      final images = {'shared-logo': _png};
      final banded = await buildBandedLetterPdf(
        report: const InvoiceReport(
          header: [ReportImage('shared-logo')],
          body: [ReportText('Document')],
          footer: [],
        ),
        pageLabel: 'Page',
        documentTitle: 'Report',
        reportImages: images,
        baseFont: pw.Font.helvetica(),
        boldFont: pw.Font.helveticaBold(),
      );
      final positioned = await buildLayoutPdf(
        document: renderLayoutDocument(
          '<report-layout><header>'
          '<image name="shared-logo"/></header>'
          '<body><text>Document</text></body></report-layout>',
          const {},
        ),
        data: const {},
        documentTitle: 'Report',
        pageLabel: 'Page',
        images: images,
        baseFont: pw.Font.helvetica(),
        boldFont: pw.Font.helveticaBold(),
      );
      for (final bytes in [banded, positioned]) {
        expect(latin1.decode(bytes), matches(RegExp(r'/Subtype\s*/Image')));
      }
    },
  );

  testWidgets(
    'upload replaces cached bytes and remains reusable on reopening',
    (tester) async {
      final repository = _Images()..reportImages['logo-jpg'] = _jpeg;
      late WidgetRef captured;
      String? selected;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(
              money: repository,
              workspace: FakeWorkspaceRepository.withWorkspace(),
            ),
            filePickerProvider.overrideWithValue(
              (group) async =>
                  XFile.fromData(_jpeg, name: 'logo.jpg', path: 'logo.jpg'),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Consumer(
              builder: (context, ref, _) {
                captured = ref;
                return Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      selected = await showReportImagePicker(context, ref);
                    },
                    child: const Text('Open'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(repository.reads, 1);
      await tester.tap(find.byKey(const ValueKey('report-image-upload')));
      await tester.pumpAndSettle();
      expect(repository.workspace, 'ws-1');
      expect(repository.type, 'image/jpeg');
      expect(
        repository.reads,
        2,
        reason: 'replacement invalidates the byte cache',
      );
      expect(
        await captured.read(reportImageBytesProvider('logo-jpg').future),
        _jpeg,
      );
      await tester.tap(find.byKey(const ValueKey('report-image-logo-jpg')));
      await tester.pumpAndSettle();
      expect(selected, 'logo-jpg');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('report-image-logo-jpg')),
        findsOneWidget,
      );
    },
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: a refused upload names the right, and '
        'works once the right is there', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final repository = _Images()..refused = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(money: repository, workspace: FakeWorkspaceRepository.withWorkspace()),
            filePickerProvider.overrideWithValue(
              (group) async => XFile.fromData(_jpeg, name: 'logo.jpg', path: 'logo.jpg'),
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: TextButton(
                  onPressed: () => showReportImagePicker(context, ref),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final upload = find.byKey(const ValueKey('report-image-upload'));
      await tester.tap(upload);
      await tester.pumpAndSettle();
      expect(find.text(l10n.reportImageUploadForbidden(l10n.permDesignDocuments)), findsOneWidget);
      expect(find.byKey(const ValueKey('report-image-logo-jpg')), findsNothing);

      repository.refused = false;
      await tester.tap(upload);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-image-logo-jpg')), findsOneWidget);
    });
  }
}
