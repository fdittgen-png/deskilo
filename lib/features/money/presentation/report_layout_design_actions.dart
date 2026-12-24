// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — export and import of a positioned layout, as user actions.
//
// The XML twin of exportReportDesign/importReportDesign: the same file
// saver and picker, the same snacks, the same error vocabulary
// (ReportDesignError) so the import dialog speaks one language for both
// formats. Kept in its own file so report_design_actions.dart stays
// about the JSON bands and neither outgrows its budget.
import 'dart:convert';

import 'package:deskilo_document_model/layout_units.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_drop.dart';
import '../../../core/files/file_picker.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/files/picked_file_limits.dart';
import '../../../core/files/picked_file_read.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/report_design_file.dart';
import '../domain/report_kind.dart';
import '../domain/report_layout_file.dart';
import 'report_design_actions.dart' show reportDesignErrorText;
import 'report_sample_data.dart';

/// Saves [layoutXml] as a file of its own and says where; the layout is written as it is, readable or not.
Future<String?> exportReportLayout(
  BuildContext context,
  WidgetRef ref, {
  required ReportKind kind,
  required String language,
  required String workspaceName,
  required String layoutXml,
  required DateTime exportedAt,
  Map<String, String> texts = const {},
}) async {
  final l10n = context.l10n;
  final content = buildReportLayoutFile(
    kind: kind,
    language: language,
    texts: texts,
    workspaceName: workspaceName,
    layoutXml: layoutXml,
    exportedAt: exportedAt,
  );
  final fileName = reportLayoutFileName(
    kindId: kind.id,
    language: language,
    workspaceName: workspaceName,
  );
  final path = await ref.read(fileSaverProvider)(bytes: utf8.encode(content), fileName: fileName);
  if (!context.mounted) return path;
  if (path == null) {
    AppSnack.error(context, l10n.commonSaveFailed);
  } else {
    AppSnack.success(context, l10n.commonSavedTo(path));
  }
  return path;
}

/// What a layout file is: the same group for the picker and the drop.
XTypeGroup _reportLayoutTypes(AppLocalizations l10n) => XTypeGroup(
  label: l10n.reportLayoutFileTypeLabel,
  extensions: const ['xml'],
  mimeTypes: const ['application/xml', 'text/xml'],
);

/// #3818 — [child] also takes a layout file dropped onto it, handed to
/// [onFile]: the editor's layout import.
class ReportLayoutDropZone extends StatelessWidget {
  const ReportLayoutDropZone({
    required this.onFile,
    required this.enabled,
    required this.child,
    super.key,
  });

  final Future<void> Function(XFile file) onFile;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => FileDropZone(
    typeGroup: _reportLayoutTypes(context.l10n),
    onFile: onFile,
    enabled: enabled,
    child: child,
  );
}

/// Picks a layout file and returns its `<report-layout>` as it stands there, or null when cancelled or refused: the
/// refusal is shown with its reason and, for a fault in the layout, with its place. The layout is checked with the sample
/// data the designer shows. A file already in hand ([dropped]) skips the picker.
Future<ReportLayoutFile?> importReportLayout(
  BuildContext context,
  WidgetRef ref, {
  required ReportKind kind,
  required int reminderLevels,
  XFile? dropped,
}) async {
  final l10n = context.l10n;
  final file =
      dropped ?? await ref.read(filePickerProvider)(_reportLayoutTypes(l10n));
  if (file == null) return null; // cancelled
  if (!context.mounted) return null;
  final maxBytes = ref.read(pickedFileLimitProvider(PickedFileKind.reportDesign));
  final content =
      await contentOrSay(context, readPickedText(file, maxBytes: maxBytes));
  if (content == null) return null;
  try {
    return parseReportLayoutFile(content,
        sample: sampleReportData(l10n), expectedKind: kind, reminderLevels: reminderLevels);
  } on ReportDesignException catch (e, st) {
    // trace-exempt: a refused file is the user's to see, not a fault to
    // trace — the reason is shown in the snack, in their language.
    assert(st.toString().isNotEmpty, 'a caught error has a stack');
    if (context.mounted) {
      AppSnack.error(context, reportDesignErrorText(l10n, e.error));
    }
    return null;
  } on LayoutException catch (e, st) {
    // The person reads the place and the cause in their language; the parser's own words are for the trace.
    TraceLogger.instance.warn('money', 'layout import refused at ${e.detail} (${e.error.name})',
        error: e.cause ?? e, stackTrace: e.stackTrace ?? st);
    if (context.mounted) AppSnack.error(context, layoutErrorText(l10n, e));
    return null;
  }
}

/// Why a layout was refused, in one sentence that names the place.
@visibleForTesting
String layoutErrorText(AppLocalizations l10n, LayoutException refusal) {
  final place = refusal.place;
  return switch (refusal.error) {
    LayoutError.malformed => l10n.reportLayoutErrorMalformed(place),
    LayoutError.notALayout => l10n.reportLayoutErrorNotALayout(place),
    LayoutError.unsupportedVersion => l10n.reportLayoutErrorVersion(place),
    LayoutError.unknownElement => l10n.reportLayoutErrorElement(place),
    LayoutError.badAttribute => l10n.reportLayoutErrorAttribute(place),
    LayoutError.badUnit => l10n.reportLayoutErrorUnit(place),
    LayoutError.liquid => l10n.reportLayoutErrorLiquid(place),
    LayoutError.tooTall => l10n.reportLayoutErrorTooTall(place),
    LayoutError.looseText => l10n.reportLayoutErrorLooseText(place),
    LayoutError.doubledZone => l10n.reportLayoutErrorDoubled(place),
  };
}
