// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' show TtfParser;

import '../../../../core/files/pdf_glyph_gap_notice.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/invoice_report.dart';

/// The warning above the quick preview that names the characters of
/// [reports] the PDF's embedded fonts have no glyph for. The PDF leaves them
/// out, and the person learns it here instead of on paper. Used by
/// `showReportQuickPreview`. Nothing shows while the fonts are read, nor
/// when every character can be drawn.
class PreviewGlyphGapNotice extends StatefulWidget {
  const PreviewGlyphGapNotice({super.key, required this.reports});

  /// The document and its annexes, as the preview shows them.
  final List<InvoiceReport> reports;

  /// The fonts every document PDF draws with. The preview reads their own
  /// character maps rather than Flutter's fonts, which draw far more than
  /// the PDF can.
  static const fontAssets = [
    'assets/fonts/Roboto-Regular.ttf',
    'assets/fonts/Roboto-Bold.ttf',
  ];

  @override
  State<PreviewGlyphGapNotice> createState() => _PreviewGlyphGapNoticeState();
}

/// Holds the one font read of a notice, so a rebuild does not read again.
class _PreviewGlyphGapNoticeState extends State<PreviewGlyphGapNotice> {
  late final Future<List<int>> _gaps = _read();

  /// Returns the characters of the reports that are missing from either
  /// font: a heading prints in bold and body text in regular, and the
  /// warning must hold for both.
  Future<List<int>> _read() async {
    final fonts = [
      for (final asset in PreviewGlyphGapNotice.fontAssets)
        TtfParser(await rootBundle.load(asset)),
    ];
    bool drawable(int rune) =>
        fonts.every((font) => font.charToGlyphIndexMap.containsKey(rune));
    return {
      for (final report in widget.reports) ...reportGlyphGaps(report, drawable),
    }.toList();
  }

  /// Shows the warning once the fonts are read; nothing before, so the
  /// preview never flashes a warning it then withdraws.
  @override
  Widget build(BuildContext context) => FutureBuilder<List<int>>(
    future: _gaps,
    builder: (context, snapshot) {
      final gaps = snapshot.data ?? const [];
      if (gaps.isEmpty) return const SizedBox.shrink();
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        key: const ValueKey('report-preview-glyph-gaps'),
        padding: const EdgeInsets.only(
          left: AppSpacing.lg,
          top: AppSpacing.xs,
          right: AppSpacing.lg,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_outlined, color: scheme.error),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                context.l10n.reportPreviewGlyphGap(glyphGapList(gaps)),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.error),
              ),
            ),
          ],
        ),
      );
    },
  );
}
