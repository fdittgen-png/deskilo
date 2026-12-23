// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms its reader holds, week by week, and the way to reserve one: for a practitioner who may reserve and reads no
// roster. It shows what the server answers about the reader's own reservations and nothing else of the studio. A notice
// that the business reserved or moved a room leads here, to the week and the reservation it speaks of. Whoever issues
// invoices finds here the rooms hired, day by day, and opens one to invoice it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/calendar/calendar_item.dart' show CalendarGroup;
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/calendar/calendar_week_strip.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../domain/session_room_reservations.dart';
import '../providers/session_room_hire_providers.dart' show invoicesRoomHireProvider;
import '../providers/session_room_reservation_providers.dart';
import 'session_room_hold_sheet.dart';
import 'widgets/session_room_holds.dart';

/// What the page is called for its reader: their own rooms, or the rooms reserved for one who reads it to invoice them.
String sessionMyRoomsTitle(AppLocalizations l10n, {required bool reservesOwn, required bool invoices}) =>
    invoices && !reservesOwn ? l10n.sessionRoomHoldsTitle : l10n.sessionMyRoomsTitle;

/// The reader's own rooms, a week at a time, and for whoever invoices the hire of rooms those of the day.
class SessionMyRoomsScreen extends ConsumerStatefulWidget {
  const SessionMyRoomsScreen({this.reservationId, this.at, super.key});

  /// The query of the page's address that names a reservation to open, and the one with the moment it starts.
  static const reservationQuery = 'reservation', atQuery = 'at';

  /// The reservation a notice leads to; null when the page is opened for itself.
  final String? reservationId;

  /// When it starts: the page opens on that week.
  final DateTime? at;

  @override
  ConsumerState<SessionMyRoomsScreen> createState() => _SessionMyRoomsScreenState();
}

class _SessionMyRoomsScreenState extends ConsumerState<SessionMyRoomsScreen> {
  /// The day chosen, once one was; the day a notice speaks of or today until then.
  DateTime? _day;

  /// Whether the reservation a notice leads to was opened already: closing it does not open it again.
  bool _opened = false;

  @override
  void didUpdateWidget(SessionMyRoomsScreen old) {
    super.didUpdateWidget(old);
    if (old.reservationId == widget.reservationId && old.at == widget.at) return;
    _day = null;
    _opened = false;
  }

  /// Opens the reservation of the notice among [holds], once.
  void _openNoticed(String workspaceId, List<RoomHold> holds) {
    final hold = holds.where((h) => h.details?.reservationId == widget.reservationId).firstOrNull;
    if (_opened || hold == null) return;
    _opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(RoomHoldSheet.open(context, ref, workspaceId: workspaceId, hold: hold));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final dateOf = ref.watch(businessDateOfProvider);
    final today = dateOf(ref.watch(clockProvider).now());
    final noticed = switch (widget.at) {
      final at? => dateOf(at),
      null => null,
    };
    final reservesOwn = ref.watch(mayReserveOwnRoomsProvider), invoices = ref.watch(invoicesRoomHireProvider);
    final title = sessionMyRoomsTitle(l10n, reservesOwn: reservesOwn, invoices: invoices);
    return Scaffold(
      appBar: pageBar(
        context,
        title: title,
        actions: [HelpDot(title, anchor: reservesOwn || !invoices ? HelpAnchor.sessionRoomReserve : HelpAnchor.sessionRoomHire)],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: _week(workspaceId, _day ?? noticed ?? today, today, noticed),
            ),
    );
  }

  Widget _week(String workspaceId, DateTime day, DateTime today, DateTime? noticed) {
    final l10n = context.l10n;
    final weekStart = startOfWeek(day, weekStartOf(appFormatOf(context)));
    final week = roomHoldWeek(workspaceId, weekStart);
    final holds = ref.watch(sessionRoomHoldsProvider(week)).shownRead(filming: ref.watch(recordingPrivacyProvider));
    final read = holds.value ?? const <RoomHold>[]; // empty-ok: marked once read
    final own = [for (final h in read) if (h.mine) h];
    final invoices = ref.watch(invoicesRoomHireProvider);
    final invoicesOnly = invoices && !ref.watch(mayReserveOwnRoomsProvider) && own.isEmpty;
    final dateOf = ref.watch(businessDateOfProvider);
    void show(DateTime d) => setState(() => _day = d);
    if (widget.reservationId != null) _openNoticed(workspaceId, own);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              key: const ValueKey('my-rooms-week-before'),
              icon: const Icon(Icons.chevron_left),
              onPressed: () => show(addCalendarDays(day, -DateTime.daysPerWeek)),
              label: Text(l10n.sessionMyRoomsWeekBefore),
            ),
            TextButton.icon(
              key: const ValueKey('my-rooms-week-after'),
              icon: const Icon(Icons.chevron_right),
              onPressed: () => show(addCalendarDays(day, DateTime.daysPerWeek)),
              label: Text(l10n.sessionMyRoomsWeekAfter),
            ),
          ],
        ),
        CalendarWeekStrip(
          weekStart: weekStart,
          selectedDay: day,
          today: today,
          groupsByDay: {for (final h in invoices ? read : own) if (h.details != null) dateOf(h.heldFrom): const {CalendarGroup.bookings}},
          countsByDay: const {},
          onSelect: show,
        ),
        if (day != today)
          TextButton(
            key: const ValueKey('my-rooms-today'),
            onPressed: () => show(today),
            child: Text(l10n.calendarToday),
          ),
        const FormGap(),
        RoomReserveButton(workspaceId: workspaceId, day: day),
        if (holds.hasValue && _gone(own, day, noticed))
          Text(l10n.sessionMyRoomsGone, key: const ValueKey('my-rooms-gone')),
        // the first of the two lists says itself that it loads or failed
        if (!invoicesOnly) ...[
          SessionRoomHolds(workspaceId: workspaceId, day: day, weekStart: weekStart, mine: true),
          if (holds is AsyncData && own.isEmpty) Text(l10n.sessionMyRoomsNone, key: const ValueKey('my-rooms-none')),
        ],
        if (invoices && (invoicesOnly || holds.hasValue)) ...[
          const FormGap(),
          SessionRoomHolds(workspaceId: workspaceId, day: day, weekStart: weekStart),
          if (holds is AsyncData && read.every((h) => !roomHeldOn(h, day, dateOf)))
            Text(l10n.sessionRoomHoldsNone, key: const ValueKey('my-rooms-day-none')),
        ],
      ],
    );
  }

  /// Whether the notice's reservation is missing from [own], on the day the notice speaks of.
  bool _gone(List<RoomHold> own, DateTime day, DateTime? noticed) =>
      widget.reservationId != null &&
      !_opened &&
      day == noticed &&
      own.every((h) => h.details?.reservationId != widget.reservationId);
}
