// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — the page-true quick preview of a positioned layout.
//
// Renders the CURRENT (unsaved) layout XML against the same data the
// band preview uses, resolves the images it names from the library, and
// shows one sheet of the document's paper through the mirror. Whether the layout
// can be filled at all is asked before (PreparedLetter, ReportDraftDocuments).
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/report_layout/layout_render.dart';
import '../report_layout_actions.dart' show layoutImage;
import 'report_layout_preview.dart';
import 'report_preview.dart' show PreviewName, ZoomablePages;
import 'report_preview_glyph_gaps.dart';

/// What a document adds to its layout on screen, as its file does: its own
/// [images] by name, the [notices] under its body and the word before a page's
/// number. [simulated] says that the data is a sample, and [named] names the
/// document; both read as they do over bands ([showReportQuickPreview]).
typedef LayoutPreviewDetails = ({
  Map<String, Uint8List> images,
  List<String> notices,
  String pageLabel,
  bool simulated,
  PreviewName? named,
});

/// Shows [layoutXml] filled with [data] as one sheet, with what the document
/// adds to it in [details]. The caller has made sure that it can be filled.
Future<void> showLayoutQuickPreview(
  BuildContext context,
  WidgetRef ref, {
  required String layoutXml,
  required Map<String, Object?> data,

  /// #4119 -- the paper the document is printed on; null keeps the design's own.
  Paper? paper,
  required LayoutPreviewDetails details,
}) async {
  final l10n = context.l10n;
  final named = details.named;
  final made = renderLayoutDocument(layoutXml, data);
  final document = _withNotices(paper == null ? made : made.onPaper(paper), details.notices);
  final images = <String, Uint8List>{...details.images};
  for (final name in layoutDocumentImageNames(document).difference(images.keys.toSet())) {
    // #2586 — a preview leaves a failed image out (its slot shows the
    // name); only a truly absent one is silent.
    try {
      final bytes = await layoutImage(ref, name);
      if (bytes != null) images[name] = bytes;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'report image fetch failed',
          error: e, stackTrace: st);
    }
  }
  if (!context.mounted) return;
  await showAppDialog<void>(
    context: context,
    builder: (context) => AppDialog(
      child: ConstrainedBox(
        // content-fit: a dialog holding one paper page drawn at a size its text is read at
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 900),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.lg,
                top: AppSpacing.md,
                right: AppSpacing.lg,
              ),
              child: Text(
                named?.title ?? (details.simulated ? l10n.reportPreviewSimulated : l10n.reportQuickView),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            PreviewGlyphGapNotice(reports: [layoutWords(document, data)]),
            Flexible(
              child: ZoomablePages(
                paper: document.paper,
                children: [
                  LayoutPageView(
                    document: document,
                    data: data,
                    images: images,
                    pageLabel: details.pageLabel,
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (named?.download case final download?)
                      TextButton(
                        key: const ValueKey('report-preview-download'),
                        onPressed: () {
                          Navigator.of(context).pop();
                          download();
                        },
                        child: Text(l10n.invoiceDownload),
                      ),
                    TextButton(
                      key: ValueKey('report-layout-preview-dialog-close-2-$layoutXml'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.commonClose),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// [document] with the [notices] under its body, where the file prints them.
LayoutDocument _withNotices(LayoutDocument document, List<String> notices) => notices.isEmpty
    ? document
    : LayoutDocument(
        page: document.page,
        margin: document.margin,
        marginTop: document.marginTop,
        marginBottom: document.marginBottom,
        header: document.header,
        continuation: document.continuation,
        body: LayoutZone(
          children: [...document.body.children, for (final notice in notices) LayoutText(notice)],
          height: document.body.height,
          y: document.body.y,
        ),
        footer: document.footer,
        recipient: document.recipient,
      );
