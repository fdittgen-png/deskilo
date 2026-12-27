// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a lease is used: its places in one week with their classes and bookings, the way to the calendar of each, and what ends
// with the lease. Whoever may read the lease reads this too.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../domain/premises_lease.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/place_calendar_seam.dart';
import '../../providers/premises_lease_providers.dart';
import 'lease_date_button.dart';
import 'premises_lease_after.dart';
import 'premises_lease_places.dart';

/// Opens how [lease] is used, on the week of today.
Future<void> showLeaseUseSheet(BuildContext context, String workspaceId, PremisesLease lease) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _LeaseUseView(workspaceId: workspaceId, lease: lease),
);

/// The week of a lease, with the steps to another one.
class _LeaseUseView extends ConsumerStatefulWidget {
  const _LeaseUseView({required this.workspaceId, required this.lease});

  final String workspaceId;
  final PremisesLease lease;

  @override
  ConsumerState<_LeaseUseView> createState() => _LeaseUseViewState();
}

class _LeaseUseViewState extends ConsumerState<_LeaseUseView> {
  late DateTime _monday = _mondayOf(ref.read(businessDayProvider));

  /// The Monday of the week of [day].
  static DateTime _mondayOf(DateTime day) => DateTime(day.year, day.month, day.day - day.weekday + 1);

  /// The day [days] after the Monday shown.
  DateTime _after(int days) => DateTime(_monday.year, _monday.month, _monday.day + days);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final days = appFormatOf(context).dates(DateShape.date);
    final asked = leaseUseProvider((workspaceId: widget.workspaceId, leaseId: widget.lease.id, monday: _monday));
    return SheetShell(
      title: l10n.leaseUseTitle,
      children: [
        Row(
          children: [
            Expanded(child: Text(widget.lease.premises, style: Theme.of(context).textTheme.bodySmall)),
            HelpDot(l10n.leaseUseTitle, anchor: MoneyHelpAnchor.moneyPurchasesLeaseUse),
          ],
        ),
        Row(
          children: [
            IconButton(
              key: const ValueKey('lease-use-previous'),
              tooltip: l10n.leaseUsePrevious,
              onPressed: () => setState(() => _monday = _after(-7)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                l10n.leaseUseWeek(days.format(_monday), days.format(_after(6))),
                key: const ValueKey('lease-use-week'),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              key: const ValueKey('lease-use-next'),
              tooltip: l10n.leaseUseNext,
              onPressed: () => setState(() => _monday = _after(7)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        LeaseDateButton(
          fieldKey: 'lease-use-day',
          label: l10n.leaseUseDay,
          value: null,
          first: DateTime(widget.lease.startsOn.year - 1),
          last: DateTime(_monday.year + 30),
          opensAt: _monday.year < widget.lease.startsOn.year - 1 ? null : _monday,
          onPicked: (day) => setState(() => _monday = _mondayOf(day)),
        ),
        const SizedBox(height: AppSpacing.sm),
        AsyncReadBody<LeaseUse>.part(
          value: ref.watch(asked).settledRead,
          onRetry: () => ref.invalidate(asked),
          data: (use) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (use.places.isEmpty) Text(l10n.leaseUseNoPlaces, key: const ValueKey('lease-use-empty')),
              for (final place in use.places) _PlaceUse(place: place, use: use, end: widget.lease.effectiveEnd),
              if (!use.after.isEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(l10n.leaseAfterTitle, style: Theme.of(context).textTheme.titleMedium),
                LeaseAfterList(key: const ValueKey('lease-after'), after: use.after),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One place in the week of [use]: what can be done with it, what stands on it, and the way to its calendar.
class _PlaceUse extends ConsumerWidget {
  const _PlaceUse({required this.place, required this.use, required this.end});

  final LeasePlaceUse place;
  final LeaseUse use;

  /// The last day of the lease, when it has one.
  final DateTime? end;

  /// The days of the week on which it is covered, in words; null when they are all of them.
  String? _days(BuildContext context) {
    final from = place.from, last = [?place.to, ?end].fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    return leaseDaysText(
      context,
      from != null && from.isAfter(use.from) ? from : null,
      last != null && last.isBefore(use.to) ? last : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final open = ref.watch(placeCalendarOpenerProvider);
    final gone = place.path.isEmpty;
    return Card(
      key: ValueKey('lease-use-${place.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(gone ? l10n.leasePlaceGone : place.path.join(PlanPlaces.pathMark), style: text.titleSmall),
            if (_days(context) case final days?) Text(days, style: text.bodySmall),
            Text(place.bookable ? l10n.leaseUseBookable : l10n.leaseUseNotBookable, style: text.bodySmall),
            if (place.rooms.isNotEmpty)
              Text(l10n.leaseUseRooms(place.rooms.length, place.rooms.join(', ')), style: text.bodySmall),
            if (place.unused) Text(l10n.leaseUseUnused, key: ValueKey('lease-use-unused-${place.id}')),
            if (place.classesTotal > 0)
              LeaseUseGroup.standing(
                context,
                l10n.leaseUseClasses(place.classesTotal),
                place.classes,
                place.classesTotal,
                named: true,
              ),
            if (place.bookingsTotal > 0)
              LeaseUseGroup.standing(
                context,
                l10n.leaseUseBookings(place.bookingsTotal),
                place.bookings,
                place.bookingsTotal,
              ),
            if (open != null && !gone)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: ValueKey('lease-use-calendar-${place.id}'),
                  onPressed: () => open(context, place.ref, use.from),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(l10n.leaseUseCalendar),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
