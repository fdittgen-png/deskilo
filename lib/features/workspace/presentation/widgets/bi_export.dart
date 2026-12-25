// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Export as PDF" on the Business analytics page: gathers, for the
// analyses the page is showing, the same content the dashboards render,
// and lays it out as a report. A section whose analysis cannot be read is
// left out of the report and said — never printed with a made-up figure.
//
// [BiSnapshotPrinter] prints an exported report's snapshot instead: its own
// print layout, inside the workspace's positioned analytics layout when one
// is designed, else inside its analytics header and footer bands.
import 'dart:async' show unawaited;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/files/file_names.dart';
import '../../../../core/files/file_saver.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/timings/timing_hooks.dart' show traceTask;
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/presentation/money_letters.dart'; // #4766 money's printing door
import '../../domain/bi_class_scope.dart' show BiPageCard;
import '../../domain/bi_export_rights.dart';
import '../../domain/bi_modules.dart' show BiDrill, BiModule;
import '../../domain/bi_query.dart';
import '../../domain/bi_report_pdf.dart';
import '../../domain/bi_report_print.dart';
import '../../domain/bi_report_snapshot.dart';
import '../../domain/bi_result.dart';
import '../../providers/bi_providers.dart';
import '../../providers/workspace_providers.dart';
import '../bi_print_strings_l10n.dart';
import 'bi_dashboard_content.dart';
import 'bi_module_section.dart' show BiModuleView, biModuleViews;
import 'bi_scope_line.dart' show biFilterInWords;
import 'bi_session_sales_views.dart' show sessionSalesBeside;
import 'bi_toolbar.dart' show biPeriodLabel;

/// What the page's own PDF says of each card, from the reads the page makes and shares.
class _PageSections {
  const _PageSections(this.ref, this.workspaceId, this.query, this.l10n, this.locale, this.now);

  final WidgetRef ref;
  final String workspaceId;

  /// The page's question; a card is asked for its period, without its groups.
  final BiQueryContext query;
  final AppLocalizations l10n;
  final String locale;
  final DateTime now;

  /// The section of [m], shown by [view] and narrowed to [filter]. Throws what the card's own read throws.
  Future<BiDashboardContent> section(BiModule m, BiModuleView view, BiFigureFilter? filter) async {
    // The same reads the page makes (and shares), period by period.
    final period = BiQueryContext(grain: query.grain, period: query.period, filter: filter);
    final result = await ref.read(
      biModuleResultProvider(workspaceId, m.id, period).future,
    );
    final grain = result.period.grain;
    final series = await ref.read(
      biModuleSeriesProvider(workspaceId, m.id, result.period,
        biSeriesLength(grain, ref.read(activeSettingsProvider)), filter).future,
    );
    BiResult? grouped;
    if (m.groupings.contains('level')) {
      grouped = await ref
          .read(
            biModuleResultProvider(
              workspaceId,
              m.id,
              BiQueryContext(
                grain: grain,
                period: BiPeriodRef.fixed(result.period),
                groupBy: 'level',
                sort: BiSort.valueDescending,
              ),
            ).future,
          )
          .then<BiResult?>((r) => r, onError: (Object _) => null);
    }
    BiResult? invoiced;
    if (m.id == 'finance.collected') {
      invoiced = await ref
          .read(
            biModuleResultProvider(
              workspaceId,
              'finance.invoiced',
              BiQueryContext(
                grain: grain,
                period: BiPeriodRef.fixed(result.period),
              ),
            ).future,
          )
          .then<BiResult?>((r) => r, onError: (Object _) => null);
    }
    final interval = biInterval(result.period);
    return biDashboardContent(
      module: m,
      view: view,
      result: result,
      series: series,
      extras: BiDashboardExtras(
        groupedByLevel: grouped,
        invoiced: invoiced,
        scope: filter == null ? null : biFilterInWords(ref, l10n, locale, workspaceId, filter, watched: false),
        beside: sessionSalesBeside(m, result, l10n, locale),
        missingGroups: query.groupBy == BiDrill.levelParameter && grouped != null ? null : query.groupBy,
      ),
      l10n: l10n,
      locale: locale,
      from: interval.from,
      to: interval.to,
      now: now,
    );
  }

  /// The sections of [cards], and how many are left out: the refused ones unasked, and those whose read failed.
  Future<({List<BiDashboardContent> sections, int left})> of(List<BiPageCard> cards) async {
    final sections = <BiDashboardContent>[];
    var left = 0;
    for (final (module: m, :filter, unapplied: _, :refused) in cards) {
      final view = biModuleViews[m.id];
      if (view == null || refused || m.unsupported(query).isNotEmpty) {
        left++;
        continue;
      }
      try {
        sections.add(await section(m, view, filter));
      } on Object catch (e, st) {
        TraceLogger.instance.warn('bi', 'report section left out (${e.runtimeType})', stackTrace: st);
        left++;
      }
    }
    return (sections: sections, left: left);
  }

  /// The PDF of [sections] in the workspace's own design where it has one; null when the page or the business was left
  /// meanwhile.
  Future<Uint8List?> print(
    BuildContext context,
    List<BiDashboardContent> sections, {
    required String workspaceName,
  }) async {
    final today = WorkspaceTime.dateOf(now);
    final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
    final period = query.current(today);
    await warmLetterDocProviders(ref, 'bi_analytics');
    if (!context.mounted || ref.read(currentWorkspaceProvider).value?.id != workspaceId) return null;
    final title = l10n.biPdfTitle;
    final subtitle = biPeriodLabel(period, l10n, locale);
    final producedOn = l10n.biPdfProduced(DateFormat.yMMMMd(locale).format(today));
    final estimateNote = l10n.biPdfEstimateNote;
    final data = withOwnerTexts(
      <String, Object?>{'workspace': workspaceName, 'period': subtitle,
        'issued': DateFormat.yMMMMd(locale).format(today)},
      invoicePdfTemplateFor(ref).texts,
    );
    final report = renderLetterDoc(context, ref, docId: 'bi_analytics', data: data);
    final layout = letterLayoutXml(ref, docId: 'bi_analytics', l10n: l10n);
    final mark = developmentMark(context, ref);
    final pageLabel = l10n.invoicePdfPage;
    Uint8List? bytes;
    if (layout != null) {
      bytes = await traceTask('bi report pdf', () => tryLayoutPdf(layoutXml: layout.xml, data: data, what: 'bi_analytics', // #4731
          print: LayoutPrint(documentTitle: title, pageLabel: pageLabel, watermark: mark,
              additionalBody: biReportBodyWidgets(sections, estimateNote)),
          font: (asset) async => pw.Font.ttf(asset.contains('Bold') ? bold : regular),
          image: (name) => layoutImage(ref, name)));
      if (bytes == null) reportRefusedDesign(layout);
    }
    return bytes ?? await traceTask<Uint8List>('bi report pdf', () => printReportBands(report, kind: 'bi_analytics', print: (report) async => buildBiReportPdf( // #4731
      title: title, workspaceName: workspaceName, subtitle: subtitle,
      producedOn: producedOn, estimateNote: estimateNote, sections: sections,
      report: report, images: await resolveReportImages(ref, report, strict: true),
      pageLabel: pageLabel, watermark: mark,
      baseFont: pw.Font.ttf(regular), boldFont: pw.Font.ttf(bold),
    )));
  }
}

/// Why there is no file, in the words of the export: the same for the export of a report and for the page's own PDF.
String biExportFailureText(AppLocalizations l10n, BiExportFailure f) => switch (f) {
  BiExportFailure.forbidden => l10n.biExportFailedForbidden,
  BiExportFailure.off => l10n.biExportFailedOff,
  BiExportFailure.tooLarge => l10n.biExportFailedTooLarge,
  BiExportFailure.stale => l10n.biExportFailedStale,
  BiExportFailure.empty => l10n.biExportFailedEmpty,
  BiExportFailure.week => l10n.biExportFailedWeek,
  BiExportFailure.invalid => l10n.biExportFailedInvalid,
  BiExportFailure.unavailable => l10n.biExportFailedUnavailable,
};

/// What of [cards] the reader may have at this moment.
List<BiPageCard> _cardsNow(WidgetRef ref, List<BiPageCard> cards) =>
    biCardsAllowed(cards, ref.read(enabledFeaturesSyncProvider), ref.read(myPermissionsProvider));

/// Why the reader gets no PDF that holds [held] at this moment, or null when they do.
BiExportFailure? _pdfRefusal(WidgetRef ref, List<BiPageCard> held) =>
    biFormatRefusal(BiExportFormat.pdf, ref.read(enabledFeaturesSyncProvider), ref.read(myPermissionsProvider)) ??
    (_cardsNow(ref, held).any((c) => c.refused) ? BiExportFailure.forbidden : null);

/// Builds and saves the report of [cards] for [query]: each figure under its own filter, which stands beside its title.
/// The groups of a grouped page are not in it, except the levels, and each card says so. When filming begins before it is
/// handed over it counts as not made, because it carries the names read before.
/// What the reader may have is asked at the start and again before the handover, never taken from when the button was
/// drawn: a card refused by now is left out unasked, and a file that holds one refused since is refused as a whole.
Future<void> exportBiPdf(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required String workspaceName,
  required List<BiPageCard> cards,
  required BiQueryContext query,
}) async {
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final now = ref.read(clockProvider).now();
  final filmed = ref.read(recordingPrivacyProvider);
  final allowed = _cardsNow(ref, cards);
  final held = [for (final c in allowed) if (!c.refused) c];
  final refused =
      _pdfRefusal(ref, held) ?? (held.isEmpty && cards.any((c) => !c.refused) ? BiExportFailure.forbidden : null);
  if (refused != null) {
    AppSnack.error(context, biExportFailureText(l10n, refused));
    return;
  }
  try {
    await readDocumentPolicies(ref); // #3742 — the owner's template texts
    final pages = _PageSections(ref, workspaceId, query, l10n, locale, now);
    final (:sections, :left) = await pages.of(allowed);
    if (sections.isEmpty) throw StateError('nothing to report');
    if (!context.mounted) return;
    final bytes = await pages.print(context, sections, workspaceName: workspaceName);
    if (bytes == null) return;
    if (!context.mounted || ref.read(currentWorkspaceProvider).value?.id != workspaceId) return;
    final refusedNow = _pdfRefusal(ref, held);
    if (refusedNow != null) throw BiExportRefused(refusedNow);
    // the names were read before the filming began: this copy is not handed over
    if (!filmed && ref.read(recordingPrivacyProvider)) throw StateError('filming began');
    final path = await ref.read(fileSaverProvider)(
      bytes: bytes,
      fileName: '${safeFileSlug(workspaceName)}-analytics-${biPeriodFileName(query.current(WorkspaceTime.dateOf(now)), l10n, locale)}.pdf',
    );
    if (!context.mounted) return;
    if (path == null) {
      AppSnack.error(context, l10n.commonSaveFailed);
      return;
    }
    AppSnack.success(context, l10n.commonSavedTo(path));
    if (left > 0 && context.mounted) {
      AppSnack.error(
        context,
        l10n.biCardsUnavailable(left),
      );
    }
  } on Object catch (e, st) {
    TraceLogger.instance.warn('bi', 'report not made (${e.runtimeType})', stackTrace: st);
    if (!context.mounted) return;
    // a right gone meanwhile is the reason, also where a card's own read met it first
    final refusedNow = _pdfRefusal(ref, held);
    if (refusedNow != null) {
      AppSnack.error(context, biExportFailureText(l10n, refusedNow));
    } else {
      AppSnack.error(
        context,
        l10n.biPdfFailed,
        action: SnackBarAction(
          key: const ValueKey('bi-export-pdf-retry'),
          label: l10n.commonRetry,
          onPressed: () {
            if (!context.mounted) return;
            unawaited(
              exportBiPdf(
                context,
                ref,
                workspaceId: workspaceId,
                workspaceName: workspaceName,
                cards: cards,
                query: query,
              ),
            );
          },
        ),
      );
    }
  }
}

/// Prints an exported report's snapshot inside the workspace's analytics
/// header and footer: the document the preview shows, from the same
/// values. Rendering only — it writes nothing and asks the server nothing.
class BiSnapshotPrinter {
  const BiSnapshotPrinter(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// A positioned `bi_analytics` layout wins over the bands, as for every
  /// printed document; the bands are the fallback.
  Future<Uint8List> pdf(BiReportSnapshot snapshot) async {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final strings = biPrintStringsFor(context, ref);
    final document = biPrintDocument(snapshot, strings);
    final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
    await warmLetterDocProviders(ref, 'bi_analytics');
    if (!context.mounted) throw const BiExportRefused(BiExportFailure.stale);
    final data = withOwnerTexts(
      <String, Object?>{
        'workspace': snapshot.source.workspaceName,
        'period': biPeriodLabel(snapshot.period, l10n, locale),
        'issued': strings.formats.dateTime(snapshot.computedAt),
      },
      invoicePdfTemplateFor(ref).texts,
    );
    final mark = developmentMark(context, ref);
    final layout = letterLayoutXml(ref, docId: 'bi_analytics', l10n: l10n);
    if (layout != null) {
      final bytes = await tryLayoutPdf(
        layoutXml: layout.xml,
        data: data,
        what: 'bi_analytics',
        print: LayoutPrint(
          documentTitle: document.title,
          pageLabel: l10n.invoicePdfPage,
          watermark: mark,
          additionalBody: biPrintBodyWidgets(document, title: true),
        ),
        font: (asset) async => pw.Font.ttf(asset.contains('Bold') ? bold : regular),
        image: (name) => layoutImage(ref, name),
      );
      if (bytes != null) return bytes;
      if (!context.mounted) throw const BiExportRefused(BiExportFailure.stale);
      reportRefusedDesign(layout);
    }
    if (!context.mounted) throw const BiExportRefused(BiExportFailure.stale);
    final letterhead = renderLetterDoc(context, ref, docId: 'bi_analytics', data: data);
    return printReportBands(letterhead, kind: 'bi_analytics', print: (letterhead) async => buildBiPrintPdf(
      document,
      fonts: (base: pw.Font.ttf(regular), bold: pw.Font.ttf(bold)),
      pageLabel: l10n.invoicePdfPage,
      letterhead: letterhead,
      images: await resolveReportImages(ref, letterhead, strict: true),
      watermark: mark,
    ));
  }
}
