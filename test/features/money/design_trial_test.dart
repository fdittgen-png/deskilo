// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design is printed before it is stored: with a document, with the full sample and with no data. What the app ships
// passes, and one that cannot print names its document, its language, the place and the cause.
import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart' show ReportBandPart;
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/design_trial.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// The trial of [kind] with [bands] and [layout], on the sample and on no data.
DesignTrial _trial(ReportKind kind, {String lang = 'en', ReportBands bands = ReportBands.empty, String layout = ''}) => (
      kind: kind,
      lang: lang,
      bands: bands,
      layout: layout,
      paper: null,
      data: [
        withOwnerTexts(sampleReportData(lookupAppLocalizations(Locale(lang))), const {}),
        withOwnerTexts(const <String, Object?>{}, const {}),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final invoice = reportKindById('invoice')!;

  /// The standard letter of [kind] in [lang], '' where it has none.
  String letterOf(ReportKind kind, String lang) =>
      resolveLayoutXmlFor(
          template: InvoicePdfTemplate.empty,
          kindId: kind.id,
          letterStandard: true,
          l10n: lookupAppLocalizations(Locale(lang))) ??
      '';

  test('every design the app ships passes, in five languages', () async {
    for (final lang in ['en', 'fr', 'de', 'es', 'it']) {
      for (final kind in reportKinds(reminderLevels: 2)) {
        final refused = await tryDesigns([
          _trial(kind, lang: lang, bands: defaultBandsForDoc(kind.id, lookupAppLocalizations(Locale(lang))), layout: letterOf(kind, lang)),
        ]);
        expect(refused?.sentence(englishL10n), isNull, reason: '${kind.id} in $lang');
      }
    }
  });

  test('a band that cannot be filled is named with its placeholder', () async {
    final refused = await tryDesigns(
        [_trial(invoice, lang: 'fr', bands: const ReportBands(header: '# ok', footer: '{{ number | nosuchfilter }}'))]);
    expect(refused!.band, ReportBandPart.footer);
    final said = refused.sentence(englishL10n);
    for (final part in ['Invoice', 'French', 'Footer', '{{ number | nosuchfilter }}']) {
      expect(said, contains(part));
    }
  });

  test('a layout is read strictly and names the place', () async {
    const layout = '<report-layout><body><text nosuch="1">Mine</text></body></report-layout>';
    final refused = await tryDesigns([_trial(invoice, layout: layout)]);
    expect(refused!.refusal!.place, contains('nosuch'));
    expect(refused.sentence(englishL10n), contains('nosuch'));
  });

  test('the trace names the design and the place, never what the document says', () async {
    const name = 'Alice Martin';
    const line = r'{{ member | divided_by: 0 }}';
    for (final (bands, layout, place) in [
      (ReportBands.empty, '<report-layout><body><text w="{{ member }}">Mine</text></body></report-layout>', '@w'),
      (ReportBands.empty, '<report-layout><body>{{ member }}</body></report-layout>', 'body'),
      (const ReportBands(header: line), '', 'member'),
    ]) {
      final before = TraceLogger.instance.entries.toSet();
      final refused = await tryDesigns([
        (
          kind: invoice,
          lang: 'en',
          bands: bands,
          layout: layout,
          paper: null,
          data: [withOwnerTexts(const {'member': name}, const {})],
        ),
      ]);
      expect(refused, isNotNull);
      final traced = TraceLogger.instance.entries.where((entry) => !before.contains(entry)).toList();
      expect(traced, isNotEmpty);
      for (final entry in traced) {
        expect('${entry.message} ${entry.error}', isNot(contains('Alice')));
      }
      if (layout.isEmpty) continue;
      expect(traced.map((entry) => entry.message), contains(allOf(contains('invoice'), contains(place))));
      expect(refused!.sentence(englishL10n), contains(name), reason: 'the person at the screen reads it');
    }
  });

  test('ten changed designs are tried in under a second', () async {
    final kinds = reportKinds(reminderLevels: 2).where((kind) => letterOf(kind, 'en').isNotEmpty).take(10);
    final trials = [
      for (final kind in kinds)
        _trial(kind, bands: defaultBandsForDoc(kind.id, englishL10n), layout: letterOf(kind, 'en')),
    ];
    expect(trials, hasLength(10));
    await tryDesigns(trials); // the engine and the fonts are warm in the app too
    final watch = Stopwatch()..start();
    expect(await tryDesigns(trials), isNull);
    printOnFailure('${watch.elapsedMilliseconds} ms');
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)), reason: '${watch.elapsedMilliseconds} ms');
  });
}
