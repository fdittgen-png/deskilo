// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — the page-true quick preview of a positioned layout.
//
// Renders the CURRENT (unsaved) layout XML against the same data the
// band preview uses, resolves the images it names from the library, and
// shows one sheet of the document's paper through the mirror. A layout that cannot be read
// says where and why, in the dialog — the same message `check` prints —
// rather than showing a blank page.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/report_layout/layout_render.dart';
import '../../providers/money_providers.dart';
import 'report_layout_preview.dart';
import 'report_page_style.dart';

Future<void> showLayoutQuickPreview(
  BuildContext context,
  WidgetRef ref, {
  required String layoutXml,
  required Map<String, Object?> data,

  /// #4119 -- the paper the document is printed on; null keeps the design's own.
  Paper? paper,
}) async {
  final l10n = context.l10n;
  LayoutDocument document;
  try {
    final made = renderLayoutDocument(layoutXml, data);
    document = paper == null ? made : made.onPaper(paper);
  } on LayoutException catch (e, st) {
    // trace-exempt: an unreadable layout is shown to the designer with
    // its element path — the same words `check` prints — not traced.
    assert(st.toString().isNotEmpty, 'a caught error has a stack');
    if (!context.mounted) return;
    await showAppDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.reportLayoutTitle),
        content: Text(_describe(e)),
        actions: [
          TextButton(
            key: ValueKey('report-layout-preview-dialog-close-$layoutXml'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.commonClose),
          ),
        ],
      ),
    );
    return;
  }
  final images = <String, Uint8List>{};
  for (final name in layoutImageNames(document)) {
    // #2586 — a preview leaves a failed image out (its slot shows the
    // name); only a truly absent one is silent.
    try {
      final bytes = await ref.read(reportImageBytesProvider(name).future);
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
                l10n.reportLayoutPreview,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: Container(
                color: ReportPage.backdrop,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: InteractiveViewer(
                  minScale: 0.4,
                  constrained: false,
                  child: LayoutPageView(
                    document: document,
                    data: data,
                    images: images,
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: TextButton(
                  key: ValueKey('report-layout-preview-dialog-close-2-$layoutXml'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.commonClose),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The refusal, worded as `check` prints it: the error class, the
/// element path, and the cause when there is one.
String _describe(LayoutException e) =>
    '${e.error.name}: ${e.detail}${e.cause == null ? '' : '\n\n${e.cause}'}';
