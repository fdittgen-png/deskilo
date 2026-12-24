// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/invoice_report.dart';
import '../../providers/money_providers.dart';
import 'report_band_words.dart';
import 'report_image_notice.dart';
import 'report_page_style.dart';
import 'report_preview.dart';
import 'report_visual_editor.dart';

/// The PAGE-TRUE design surface (#548) — the professional-designer
/// model (Crystal Reports / DevExpress / Docentric): the three bands
/// are edited ON one white A4 page at the document's own margins, in
/// document order, with band strips as chrome, dashed page-break
/// guides where the PDF will paginate, a zoom control, and a
/// Design ↔ Preview toggle that merges the CURRENT unsaved bands with
/// live or sample data through the real report engine. Everything the
/// page shows draws through [ReportPage], the shared mirror of the PDF
/// renderer — the surface is the generated report.
///
/// #822 — on a wide screen the two sit SIDE BY SIDE ([sideBySide]);
/// the page counts its pages; a template that does not render says
/// why; an element can be sent to another band.
class ReportPageDesigner extends ConsumerStatefulWidget {
  const ReportPageDesigner({
    super.key,
    required this.header,
    required this.body,
    required this.footer,
    this.continuation = '',
    required this.headerLabel,
    required this.bodyLabel,
    required this.footerLabel,
    required this.editorKeyPrefix,
    required this.previewData,
    this.sideBySide = false,
    this.textKeys = const [],
    this.paper = Paper.a4,
  });

  /// #4119 — the sheet the document is printed on: the page, its margins'
  /// guides and the page count follow it.
  final Paper paper;

  final TextEditingController header;
  final TextEditingController body;
  final TextEditingController footer;

  /// The strip of page 2, which has no field here: the preview reads it, so that a fault in it is named before printing.
  final String continuation;
  final String headerLabel;
  final String bodyLabel;
  final String footerLabel;

  /// Keys the three band editors so a document switch rebuilds them
  /// (the host bumps its epoch into this prefix).
  final String editorKeyPrefix;

  /// The data preview merges with — the host's live data, or its
  /// sample set.
  final Map<String, Object?> Function() previewData;

  /// #880 — the owner's text keys, for the field picker.
  final List<String> textKeys;

  /// #822 — design and preview as two pages next to each other; the
  /// toggle disappears.
  final bool sideBySide;

  @override
  ConsumerState<ReportPageDesigner> createState() =>
      ReportPageDesignerState();
}

class ReportPageDesignerState extends ConsumerState<ReportPageDesigner> {
  bool _preview = false;

  /// Page scale: null = fit the available width.
  double? _zoom;

  /// #822 — the pages the designed content spans, measured after layout.
  int _pages = 1;
  final _contentKey = GlobalKey();

  final _headerKey = GlobalKey<ReportVisualEditorState>();
  final _bodyKey = GlobalKey<ReportVisualEditorState>();
  final _footerKey = GlobalKey<ReportVisualEditorState>();

  /// '100 %' — a number, not a translatable phrase.
  String _zoomLabel(double zoom) => appFormatOf(context).fractionPercent(zoom);

  /// The bands the preview merges with the data.
  ReportBands get _bands => ReportBands(
        header: widget.header.text,
        body: widget.body.text,
        footer: widget.footer.text,
        continuation: widget.continuation,
      );

  GlobalKey<ReportVisualEditorState> _keyOf(String band) =>
      switch (_Band.values.asNameMap()[band]) {
        _Band.body => _bodyKey,
        _Band.footer => _footerKey,
        _Band.header || null => _headerKey,
      };

  /// #822 — an image lands after the selection of the band that has
  /// one, else at the end of the header (a logo's natural home).
  void insertImage(String name) {
    final target = [_headerKey, _bodyKey, _footerKey]
            .map((k) => k.currentState)
            .where((s) => s?.hasSelection ?? false)
            .firstOrNull ??
        _headerKey.currentState;
    target?.insertLine(ReportVisualLine(ReportLineKind.image, name));
  }

  void _moveToBand(ReportVisualLine line, String band) {
    _keyOf(band).currentState?.insertLine(line);
  }

  /// The white page: margins, guides, and [content] on the printable
  /// area. Print colors — never the app theme.
  Widget _page(Widget content, {Key? key}) => Container(
        key: key,
        width: ReportPage.widthOf(widget.paper),
        constraints:
            BoxConstraints(minHeight: ReportPage.heightOf(widget.paper)),
        decoration: const BoxDecoration(
          color: ReportPage.paper,
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: ReportPage.margins,
        child: Stack(
          children: [
            // Margin + page-break guides: designer chrome over the
            // printable area, so the owner SEES the geometry the PDF
            // will honor.
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: ReportPage.chrome.withValues(alpha: .25),
                      width: .5,
                    ),
                  ),
                  child: CustomPaint(
                    painter: PageBreakGuidePainter(paper: widget.paper),
                  ),
                ),
              ),
            ),
            content,
          ],
        ),
      );

  /// Fit-to-width, or a fixed zoom with sideways panning.
  Widget _zoomed(Widget page) {
    final zoom = _zoom;
    if (zoom == null) {
      // #3947 — the page says how much it is shrunk, so the controls drawn
      // on it stay targets of the kit's size on screen.
      return LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topCenter,
          child: ReportPageScale(
            scale: constraints.maxWidth < ReportPage.widthOf(widget.paper)
                ? constraints.maxWidth / ReportPage.widthOf(widget.paper)
                : 1,
            child: page,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: ReportPage.widthOf(widget.paper) * zoom,
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topLeft,
          child: ReportPageScale(scale: zoom, child: page),
        ),
      ),
    );
  }

  Widget _designContent() {
    final bands = {
      'header': widget.headerLabel,
      'body': widget.bodyLabel,
      'footer': widget.footerLabel,
    };
    Map<String, String> others(String band) =>
        {for (final e in bands.entries) if (e.key != band) e.key: e.value};
    return Column(
      key: _contentKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ReportVisualEditor(
          textKeys: widget.textKeys,
          paper: widget.paper,
          key: _headerKey,
          controller: widget.header,
          label: widget.headerLabel,
          bandKey: 'visual-header',
          bandChoices: others('header'),
          onMoveToBand: _moveToBand,
        ),
        ReportVisualEditor(
          textKeys: widget.textKeys,
          paper: widget.paper,
          key: _bodyKey,
          controller: widget.body,
          label: widget.bodyLabel,
          bandKey: 'visual-body',
          bandChoices: others('body'),
          onMoveToBand: _moveToBand,
        ),
        ReportVisualEditor(
          textKeys: widget.textKeys,
          paper: widget.paper,
          key: _footerKey,
          controller: widget.footer,
          label: widget.footerLabel,
          bandKey: 'visual-footer',
          bandChoices: others('footer'),
          onMoveToBand: _moveToBand,
        ),
      ],
    );
  }

  Widget _previewContent(AppLocalizations l10n) {
    final data = widget.previewData();
    final report = renderReportBands(bands: _bands, data: data);
    if (report == null) {
      // #822 — say WHAT is wrong, not that something is.
      final fault = reportBandsError(bands: _bands, data: data);
      final why = fault == null ? '' : reportBandFaultText(fault, l10n);
      return Text(
        l10n.reportDesignerError(why),
        key: const ValueKey('report-designer-preview-error'),
        style: const TextStyle(fontSize: 10, color: ReportPage.accent),
      );
    }
    final images = <String, Uint8List>{};
    final failed = <String, Object>{};
    for (final name in reportImageRefs(report)) {
      final loaded = ref.watch(reportImageBytesProvider(name));
      final bytes = loaded.value;
      if (bytes != null) images[name] = bytes;
      // #4414 kept: collects the pictures the notice names
      if (loaded.hasError) failed[name] = loaded.error!;
    }
    final view = KeyedSubtree(
      key: const ValueKey('report-designer-preview'),
      child: ReportBlocksView(report: report, images: images),
    );
    if (failed.isEmpty) return view;
    // #2586 — a read that failed is named with its reason and can be retried.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final MapEntry(key: name, value: error) in failed.entries)
          ReportImageNotice(
            name: name,
            error: error,
            onRetry: () => ref.invalidate(reportImageBytesProvider(name)),
          ),
        view,
      ],
    );
  }

  /// #822 — count the pages the designed content spans, once laid out.
  void _measurePages() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _contentKey.currentContext?.size?.height;
      if (height == null) return;
      final pages = (height / ReportPage.contentHeightOf(widget.paper)).ceil().clamp(1, 999);
      if (pages != _pages) setState(() => _pages = pages);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final showDesign = widget.sideBySide || !_preview;
    final showPreview = widget.sideBySide || _preview;
    if (showDesign) _measurePages();
    // Tab walks the lines as they stand in the design. Led by their places on the page it can pass one over where the
    // lines of two columns stand at almost the same height.
    final design = _page(FocusTraversalGroup(policy: WidgetOrderTraversalPolicy(), child: _designContent()),
        key: const ValueKey('report-designer-page'));
    final preview = _page(_previewContent(l10n));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #1056 — a Row here overflowed by 194 px on a 360 dp phone: the
        // segmented button, the page count and the zoom menu do not fit on
        // one line, and Flex answers that by clipping. A Wrap puts the zoom
        // on its own line instead. On a wide screen spaceBetween lays it out
        // exactly as the Row did.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
            // Design ↔ Preview: the Docentric loop — same page, fields
            // or merged data. Side by side, both are always there.
            if (!widget.sideBySide)
              SegmentedButton<bool>(
                key: const ValueKey('report-designer-mode'),
                showSelectedIcon: false,
                // #3947 — both segments are targets of the kit's size.
                style: const ButtonStyle(
                  visualDensity: VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.padded,
                  minimumSize: WidgetStatePropertyAll(
                      Size(0, KitMetrics.minTarget)),
                ),
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.design_services_outlined,
                        size: 18),
                    label: Text(l10n.reportDesignerDesign),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: Text(l10n.reportDesignerPreview),
                  ),
                ],
                selected: {_preview},
                onSelectionChanged: (selection) =>
                    setState(() => _preview = selection.first),
              ),
            ]),
            // Its own Wrap child, not part of the group: on a phone the
            // segmented button alone fills the line, and the page count is
            // the one thing here that reads perfectly well underneath.
            Text(
              l10n.reportDesignerPages(_pages),
              key: const ValueKey('report-designer-pages'),
              style: theme.textTheme.labelSmall,
            ),
            // A null choice answers nothing — fit-width travels as the 0
            // sentinel instead.
            ChoiceMenuButton<double>(
              key: const ValueKey('report-designer-zoom'),
              tooltip: l10n.reportDesignerZoom,
              onSelected: (zoom) =>
                  setState(() => _zoom = zoom == 0 ? null : zoom),
              choices: () => [
                MenuChoice(
                  key: const ValueKey('report-designer-zoom-fit'),
                  value: 0.0,
                  checked: _zoom == null,
                  label: l10n.reportDesignerZoomFit,
                ),
                for (final zoom in const [0.75, 1.0, 1.5])
                  MenuChoice(
                    key: ValueKey('report-designer-zoom-$zoom'),
                    value: zoom,
                    checked: _zoom == zoom,
                    label: _zoomLabel(zoom),
                  ),
              ],
              // #3947 — the zoom menu is a target of the kit's size.
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    minHeight: KitMetrics.minTarget),
                child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.zoom_in, size: 20),
                  Text(
                    _zoom == null
                        ? (l10n.reportDesignerZoomFit)
                        : _zoomLabel(_zoom!),
                    style: theme.textTheme.labelSmall,
                  ),
                ]),
                ),
              ),
            ),
          ],
        ),
        // The desk the paper lies on.
        Container(
          color: ReportPage.backdrop,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: widget.sideBySide
              ? Row(
                  key: const ValueKey('report-designer-side-by-side'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _zoomed(design)),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: _zoomed(preview)),
                  ],
                )
              : _zoomed(showPreview ? preview : design),
        ),
      ],
    );
  }
}

/// #4418 -- the bands of a report page, by the names [ReportBands] keys them.
enum _Band { header, body, footer }
