// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import 'report_page_style.dart';
import 'report_visual_editor_actions.dart';

/// A line on its way: the band it left, its place there, and the editor of that band, which gives the line away when it is
/// dropped in another one.
typedef ReportLineDrag = ({String band, int index, ReportVisualEditorActions from});

/// The line that is dragged now, null while none is. Every band of the page reads it, to open its place to drop.
final reportLineDragProvider =
    NotifierProvider.autoDispose<ReportLineDragging, ReportLineDrag?>(ReportLineDragging.new);

/// Holds the line that is dragged between its lift and its drop.
class ReportLineDragging extends Notifier<ReportLineDrag?> {
  @override
  ReportLineDrag? build() => null;

  /// [drag] was lifted from its place.
  void lift(ReportLineDrag drag) => state = drag;

  /// The line was dropped, or let go where nothing takes it.
  void end() => state = null;
}

/// A line of a band that a long press lifts: [feedback] follows the finger on a paper [width] wide.
class ReportLineDragSource extends ConsumerWidget {
  /// Makes [child] the handle of [drag].
  const ReportLineDragSource({
    super.key,
    required this.drag,
    required this.width,
    required this.feedback,
    required this.child,
  });

  /// What the drag carries.
  final ReportLineDrag drag;

  /// The width of the band, which the line keeps under the finger.
  final double width;

  /// The line as it looks on the page.
  final Widget feedback;

  /// The line in its place.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LongPressDraggable<ReportLineDrag>(
        data: drag,
        axis: Axis.vertical,
        onDragStarted: () => ref.read(reportLineDragProvider.notifier).lift(drag),
        onDragEnd: (_) => ref.read(reportLineDragProvider.notifier).end(),
        feedback: Material(
          color: Colors.transparent,
          child: Opacity(
            opacity: .85,
            child: Container(
              width: width,
              color: ReportPage.paper,
              padding: const EdgeInsets.all(AppSpacing.xxs),
              child: feedback,
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: .3, child: child),
        child: Tooltip(
          message: context.l10n.reportDesignerDrag,
          waitDuration: _hoverHint,
          // Hover only: a long-press tooltip would win the long press
          // the drag needs.
          triggerMode: TooltipTriggerMode.manual,
          child: child,
        ),
      );
}

/// A place where a dragged line can land. A line above [child] lights up while [accepts] says yes to the line over it; a
/// line it refuses leaves the place dark and is not taken.
class ReportLineDropPlace extends ConsumerWidget {
  /// A place before [child], or the [last] one of its band.
  const ReportLineDropPlace({
    super.key,
    required this.accepts,
    required this.onDrop,
    required this.child,
    this.last = false,
  });

  /// Whether the line may land here.
  final bool Function(ReportLineDrag drag) accepts;

  /// Puts the line here.
  final void Function(ReportLineDrag drag) onDrop;

  /// What stands here.
  final Widget child;

  /// The end of a band: it grows to a whole touch target while a line is dragged, however far the page is shrunk.
  final bool last;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An editor that went away in the middle of a drag never says that it ended.
    final open = last && (ref.watch(reportLineDragProvider)?.from.mounted ?? false);
    return DragTarget<ReportLineDrag>(
      onWillAcceptWithDetails: (details) => accepts(details.data),
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, _) => Container(
        constraints: BoxConstraints(minHeight: open ? ReportPageScale.onPage(context, KitMetrics.minTarget) : 0),
        decoration: candidates.isEmpty
            ? const BoxDecoration()
            : BoxDecoration(
                border: Border(
                    top: BorderSide(
                        color: Theme.of(context).colorScheme.primary, width: 2))),
        child: child,
      ),
    );
  }
}

/// How long the pointer rests on a line before the drag hint shows.
const Duration _hoverHint = Duration(seconds: 1);
