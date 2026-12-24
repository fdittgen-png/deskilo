// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/calendar/calendar_item.dart';
import '../../../../core/calendar/calendar_kind_labels.dart';
import '../../../../core/calendar/class_role.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/ui/calendar/calendar_group_style.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../events/presentation/event_labels.dart';
import '../../../events/providers/waiting_bookings.dart';
import '../../../workspace/providers/recorded_note_words.dart';
import 'calendar_booking_title.dart';

/// One row of the hub's feed (#718): kind icon, what, who, when, and a
/// chevron — because every row leads somewhere.
class CalendarItemRow extends ConsumerWidget {
  const CalendarItemRow({
    super.key,
    required this.item,
    required this.memberName,
    required this.onTap,
    this.coloured = false,
  });

  final CalendarItem item;
  final String memberName;
  final VoidCallback onTap;

  /// #818 — the leading icon in its group's colour (the views), else
  /// the plain icon the hub always drew.
  final bool coloured;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = ref.watch(appFormatProvider);
    final time = item.until == null
        ? format.time(item.at)
        : '${format.time(item.at)}–${format.time(item.until!)}';
    final title = switch (item.kind) {
      CalendarKind.message => item.body.isEmpty
          ? item.title
          : ref.watch(notePlainTextShownProvider)(item.body),
      CalendarKind.event => _eventTitle(l10n, item),
      // #843 — the same `type.action` shape, so a decision reads like
      // the alert it decided: "Expense · validated".
      CalendarKind.validation => _validationTitle(l10n, item),
      // #818 — the two due kinds say WHAT is due, not just the number.
      CalendarKind.due =>
        l10n.calendarDueTitle(item.title),
      CalendarKind.scheduled => l10n.calendarScheduledTitle(item.title),
      CalendarKind.lease => item.isLeaseNotice
          ? l10n.calendarLeaseNotice(item.title)
          : l10n.calendarLeaseEnd(item.title),
      // #3636 — the class and its room; #5012 — a project's work and its project, read the same way.
      CalendarKind.session || CalendarKind.project => item.body.isEmpty ? item.title : l10n.calendarSessionInRoom(item.title, item.body),
      _ => item.title.isEmpty ? calendarKindLabel(l10n, item.kind) : item.title,
    };
    final money = item.amountCents == null
        ? null
        : format.money(item.amountCents!, currency: item.currency);
    // Status colours from the shared tokens (#196), which are checked
    // for contrast in both schemes — never a raw green.
    final brightness = theme.brightness;
    final amountColor = item.amountCents == null
        ? null
        : item.amountCents! >= 0
            ? AppStatusColors.successTextOf(brightness)
            : theme.colorScheme.error;
    final groupColor = calendarGroupColor(theme.colorScheme, item.kind.group);
    return ListTile(
      key: ValueKey('calendar-item-${item.id}'),
      leading: coloured
          ? CircleAvatar(
              radius: 18,
              backgroundColor: groupColor.withValues(alpha: 0.15),
              foregroundColor: groupColor,
              child: Icon(calendarKindIcon(item.kind), size: 20),
            )
          : Icon(calendarKindIcon(item.kind)),
      title: item.link is ReservationLink &&
              (item.kind == CalendarKind.reservation || item.kind == CalendarKind.checkIn || item.kind == CalendarKind.checkOut)
          ? CalendarBookingTitle(item: item)
          : Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          time,
          if (memberName.isNotEmpty) memberName,
          ?_roleLabel(l10n, item.role),
          ?_statusLabel(l10n, item, ref.watch(waitingBookingIdsProvider)),
        ].join(' · '),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (money != null)
          Text(money, style: theme.textTheme.bodyMedium?.copyWith(color: amountColor)),
        const Icon(Icons.chevron_right),
      ]),
      onTap: onTap,
    );
  }

  /// How the person leads the class of the row, in words; null when they do not.
  String? _roleLabel(AppLocalizations l10n, ClassRole? role) => switch (role) {
    ClassRole.teacher => l10n.calendarSessionYouTeach,
    ClassRole.organiser => l10n.calendarSessionYouOrganise,
    null => null,
  };

  /// `type.action` from the server, read the way the feed reads it: the
  /// type's own name and a verb — never the wire words.
  String _eventTitle(AppLocalizations l10n, CalendarItem item) {
    final parts = item.title.split('.');
    final type = EventType.values
        .where((t) => t.dbName == parts.first)
        .firstOrNull;
    final typeLabel =
        type == null ? parts.first : eventTypeLabel(l10n, type);
    final action = parts.length > 1 ? parts[1] : '';
    final actionLabel = switch (CalendarVerb.fromWire(action)) {
      CalendarVerb.created => l10n.calendarEventActionCreated,
      CalendarVerb.modified => l10n.calendarEventActionModified,
      CalendarVerb.cancelled => l10n.calendarEventActionCancelled,
      CalendarVerb.submitted => l10n.calendarEventActionSubmitted,
      CalendarVerb.approved => l10n.calendarEventActionApproved,
      CalendarVerb.rejected => l10n.calendarEventActionRejected,
      CalendarVerb.validated => l10n.calendarEventActionValidated,
      CalendarVerb.refused => l10n.calendarEventActionRefused,
      CalendarVerb.unknown => action,
    };
    final label = actionLabel.isEmpty ? typeLabel : '$typeLabel · $actionLabel';
    return l10n.calendarEventTitle(label);
  }

  /// #843 — a decision names what was decided, and the row's own
  /// person line names who decided it.
  String _validationTitle(AppLocalizations l10n, CalendarItem item) {
    final parts = item.title.split('.');
    final type = EventType.values
        .where((t) => t.dbName == parts.first)
        .firstOrNull;
    final typeLabel =
        type == null ? parts.first : eventTypeLabel(l10n, type);
    return item.decisionAccepted
        ? (l10n.calendarValidationValidated(typeLabel))
        : (l10n.calendarValidationRefused(typeLabel));
  }

  /// A status worth a word: what still waits or was refused. "applied"
  /// and "confirmed" are the normal course and say nothing.
  String? _statusLabel(AppLocalizations l10n, CalendarItem item, Set<String> waiting) {
    if (item.kind == CalendarKind.reservation) {
      final words = l10n;
      return switch (item.bookingState) {
        CalendarBookingState.reserved when switch (item.link) {
            ReservationLink(:final id) => waiting.contains(id),
            _ => false,
          } =>
          words.eventOutcomePending,
        CalendarBookingState.reserved => words.a11ySeatReserved,
        CalendarBookingState.checkedIn => words.a11ySeatOccupied,
        CalendarBookingState.completed => words.gettingStartedStateCompleted,
        CalendarBookingState.cancelled => words.gettingStartedStateCancelled,
        CalendarBookingState.released => words.gettingStartedStateReleased,
        CalendarBookingState.unknown => null,
      };
    }
    return switch (EventStatus.fromDb(item.status)) {
      EventStatus.pending => l10n.calendarEventStatusPending,
      EventStatus.rejected => l10n.calendarEventStatusRejected,
      EventStatus.expired => l10n.calendarEventStatusExpired,
      _ => null,
    };
  }
}
