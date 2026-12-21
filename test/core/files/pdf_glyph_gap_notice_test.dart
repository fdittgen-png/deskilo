// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A PDF downloaded without the quick preview (here the badge sheet, as its
// download builds it) tells the person which characters it left out, in the
// preview's words; a PDF that left nothing out says nothing.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/files/pdf_glyph_gap_notice.dart';
import 'package:deskilo/core/trace/trace_hooks.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/workspace/domain/badge_pdf.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _ttf(String path) =>
    pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

/// Builds the badge sheet for [member] with the shipped fonts, as the badge
/// download does before it saves the bytes.
Future<Uint8List> _badge(String member) => buildBadgePdf(
  workspaceName: 'Test space',
  memberName: member,
  token: 'token-0001',
  hint: 'Show this badge at the door',
  baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'),
  boldFont: _ttf('assets/fonts/Roboto-Bold.ttf'),
);

/// Pumps an app whose builder holds the notice host, as `app.dart` does.
Future<void> _pumpApp(WidgetTester tester, PdfGlyphGapNotices notices) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('page')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (_, child) => PdfGlyphGapNoticeHost(
        router: router,
        notices: notices,
        child: child!,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Lets the host's wait run out and its notice slide in. The PDF is made in
/// real time (`runAsync`), so the characters arrive there and the host's
/// timer runs on the real clock, which `pump` does not advance.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(
      PdfGlyphGapNoticeHost.settle + const Duration(milliseconds: 100),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  tearDown(() => PdfGlyphGaps.onGap = null);

  testWidgets('a downloaded PDF that left a Hebrew letter out says so, once, '
      'in the preview words, and the PDF is still made', (tester) async {
    final notices = PdfGlyphGapNotices();
    installPdfGlyphGapTrace(TraceLogger(), notices: notices);
    await _pumpApp(tester, notices);

    final bytes = await tester.runAsync(() => _badge('Dana \u05D0'));
    expect(bytes, isNotEmpty, reason: 'the notice never holds the PDF back');
    await _settle(tester);

    final l10n = AppLocalizations.of(tester.element(find.text('page')))!;
    expect(
      find.text(l10n.reportPreviewGlyphGap('\u05D0 (U+05D0)')),
      findsOneWidget,
    );
    expect(notices.take(), isEmpty, reason: 'a character is said once');
  });

  testWidgets('a downloaded PDF that drew every character says nothing', (
    tester,
  ) async {
    final notices = PdfGlyphGapNotices();
    installPdfGlyphGapTrace(TraceLogger(), notices: notices);
    await _pumpApp(tester, notices);

    final bytes = await tester.runAsync(() => _badge('Zoë François'));
    expect(bytes, isNotEmpty);
    await _settle(tester);

    expect(find.byType(SnackBar), findsNothing);
  });

  test('a combining mark is named on a dotted circle, every character with '
      'its code point', () {
    expect(
      glyphGapList([0x05D0, 0x0301]),
      '\u05D0 (U+05D0), \u25CC\u0301 (U+0301)',
    );
  });
}
