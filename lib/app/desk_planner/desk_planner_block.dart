// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The planner's session blocks, drawn on its grid (desk_planner_grid.dart): what one shows, and how one is opened and
// dragged. Kept apart from the grid so the grid keeps to its measures and its gestures.
import 'package:flutter/material.dart';

import '../../core/i18n/app_format.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../features/sessions/domain/session_plan.dart';

/// The key of a session's block.
Key _sessionKey(String id) => ValueKey('planner-session-$id');

/// One session's block on the planner's grid: its service, its hours and the other column's name, crossed out when it is
/// off. The planner and the appointments at the desk draw their sessions with it.
class PlannerBlock extends StatelessWidget {
  const PlannerBlock({required this.session, required this.other, required this.format, super.key});

  final PlannedSession session;
  final String other;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final off = session.state.isOff;
    final hours = '${format.time(session.startsAt)} – ${format.time(session.endsAt)}';
    final style = theme.textTheme.labelSmall?.copyWith(
      color: off ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onPrimaryContainer,
      decoration: off ? TextDecoration.lineThrough : null,
    );
    final label = [
      session.serviceName,
      hours,
      if (other.isNotEmpty) other,
      if (off) l10n.sessionPlannerCancelled,
    ].join(', ');
    return Semantics(
      key: _sessionKey(session.id),
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: off ? theme.colorScheme.surfaceContainerHighest : theme.colorScheme.primaryContainer,
            borderRadius: AppRadius.mdAll,
            border: BorderDirectional(
              start: BorderSide(
                color: off ? theme.colorScheme.outline : theme.colorScheme.primary,
                width: AppSpacing.xs,
              ),
            ),
          ),
          child: ClipRect(
            child: OverflowBox(
              alignment: AlignmentDirectional.topStart,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session.serviceName, maxLines: 1, overflow: TextOverflow.ellipsis, style: style?.emphasised),
                  Text(hours, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                  if (other.isNotEmpty) Text(other, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A session that can be opened (a tap, or Enter once reached with Tab) and dragged: only one the timetable made, still
/// running; any other is shown as it is. Where nothing is dropped ([dropped] false), every session still running is
/// opened and none is dragged: an appointment at the desk opens beside the grid, its move is its own command.
class PlannerMovable extends StatelessWidget {
  const PlannerMovable({
    required this.session,
    required this.onOpen,
    required this.dropped,
    required this.size,
    required this.child,
    super.key,
  });

  final PlannedSession session;

  /// Opens [session]; null: the grid is read only.
  final ValueChanged<PlannedSession>? onOpen;

  /// Whether the grid takes a session dropped on it.
  final bool dropped;
  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onOpen = this.onOpen;
    if (onOpen == null || session.state.isOff) return child;
    final open = InkWell(onTap: () => onOpen(session), child: child);
    if (!dropped) return open;
    if (session.entryId == null) return child;
    return Draggable<PlannedSession>(
      data: session,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox.fromSize(size: size, child: Opacity(opacity: 0.8, child: child)),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: child),
      child: open,
    );
  }
}
