// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 / #4733 -- a practitioner's engagements, in the practitioner's sheet: how the person works for the business, each
// with its dates, several at once. An engagement is ended (today) or added; both are saved with the practitioner, in one
// transaction (1184). An employee's line opens the member they are ("also an employee"), a contractor's or a supplied
// practitioner's the supplier ("also a supplier") -- each only to whoever may read that record, since the reader answers
// the member with the pay right and the supplier with the purchases right. A practitioner without a stated engagement
// reads "not stated".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/domain/service_item.dart';
import '../../money/providers/business_day_provider.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../domain/practitioner_engagements.dart';
import '../domain/session_resources.dart' show WeeklyHours;
import '../providers/session_providers.dart';
import 'engagement_place_sheet.dart';
import 'practitioner_engagement_dialog.dart';
import 'practitioner_engagement_words.dart';
import 'practitioner_fee_rules.dart';
import 'practitioner_hours_fields.dart';

/// What the sheet holds of the engagements while it is open: those it ends, those it gives other rooms or hours, and
/// those it adds. The sheet reads [changes] when it saves.
class PractitionerEngagementsDraft {
  /// Starts with the engagements [added] on a sheet before this one; ending one or moving it needs a practitioner who is
  /// saved, so nothing else can come along.
  PractitionerEngagementsDraft({List<EngagementDraft> added = const []}) : _added = [...added];

  final Map<String, DateTime> _ended = {};
  final Map<String, EngagementPlace> _places = {};
  final Map<String, EngagementPlaceChange> _placed = {};
  final List<EngagementDraft> _added;

  /// The rooms and the hours of [e] as the sheet has them.
  EngagementPlace _placeOf(PractitionerEngagement e) => _places[e.id] ?? (roomIds: e.roomIds, hours: e.hours);

  /// Gives [e] the rooms and the hours of [place]; what comes back to what it has is no change.
  void _place(PractitionerEngagement e, EngagementPlace place) {
    _places[e.id] = place;
    final change = EngagementPlaceChange.between(e, place);
    change.isEmpty ? _placed.remove(e.id) : _placed[e.id] = change;
  }

  /// Ends [e] today, or the day after its start when it has not begun yet.
  void _end(PractitionerEngagement e, DateTime today) {
    final from = e.validFrom;
    _ended[e.id] = from != null && !today.isAfter(from)
        ? DateTime(from.year, from.month, from.day + 1)
        : today;
  }

  EngagementChanges get changes =>
      EngagementChanges(ended: {..._ended}, placed: {..._placed}, added: [..._added]);
}

class PractitionerEngagementsFields extends ConsumerWidget {
  const PractitionerEngagementsFields({
    super.key,
    required this.workspaceId,
    required this.practitionerId,
    required this.draft,
    required this.refresh,
    required this.hoursOf,
    this.given = const {},
  });

  final String workspaceId;

  /// The editor of a week that holds the hours given, over the business's working day.
  final PractitionerHoursDraft Function(List<WeeklyHours> hours) hoursOf;

  /// The services the sheet gives the practitioner, as the sheet holds them while it is open: an engagement added may
  /// name some of them.
  final Set<String> given;

  /// Null for a practitioner not saved yet: it has no engagement to read.
  final String? practitionerId;
  final PractitionerEngagementsDraft draft;

  /// Draws the sheet again after a change.
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = practitionerId;
    return Column(
      key: const ValueKey('practitioner-engagements'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.sessionEngagementsTitle,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            HelpDot(
              l10n.sessionEngagementsTitle,
              anchor: HelpAnchor.sessionPractitionerEngagements,
            ),
          ],
        ),
        Text(
          l10n.sessionEngagementsHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const FormGap.small(),
        if (id == null)
          _list(context, ref, const [])
        else
          AsyncReadBody<List<PractitionerEngagement>>.part(
            value: ref.watch(
              practitionerEngagementsProvider((
                workspaceId: workspaceId,
                practitionerId: id,
              )),
            ).shownRead(keep: ref.watch(keepsShownPeopleProvider)),
            onRetry: () => ref.invalidate(
              practitionerEngagementsProvider((
                workspaceId: workspaceId,
                practitionerId: id,
              )),
            ),
            data: (held) => _list(context, ref, held),
          ),
      ],
    );
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    List<PractitionerEngagement> held,
  ) {
    final l10n = context.l10n;
    final today = ref.read(businessDayProvider);
    final services = ref.watch(allServicesProvider).value ?? const <ServiceItem>[]; // empty-ok: a service not read yet is not offered to an engagement, which then covers them all
    final names = {for (final s in services) s.id: s.name};
    final rooms = ref.watch(sessionRoomsProvider(workspaceId)).value ?? const []; // empty-ok: an engagement whose rooms have no name yet says that it has its own
    final lines = _EngagementWords(context, services: names, rooms: {for (final r in rooms) r.id: r.name});
    Future<void> place(EngagementPlace now, void Function(EngagementPlace next) keep) async {
      final next = await showEngagementPlaceSheet(context, workspaceId: workspaceId, place: now, hours: hoursOf(now.hours));
      if (next == null) return;
      keep(next);
      refresh();
    }
    final stated = [
      for (final e in held)
        if (e.kind.stated) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stated.isEmpty && draft._added.isEmpty)
          Text(
            l10n.sessionEngagementNotStated,
            key: const ValueKey('practitioner-engagements-not-stated'),
          ),
        for (final e in stated) ...[
          _HeldEngagement(
            key: ValueKey('practitioner-engagement-${e.id}'),
            engagement: e,
            words: lines,
            draft: draft,
            today: today,
            refresh: refresh,
            onPlace: () => place(draft._placeOf(e), (next) => draft._place(e, next)),
          ),
          PractitionerFeeRules(
            workspaceId: workspaceId,
            engagement: e,
            services: [
              for (final id in e.serviceIds.isEmpty ? given : e.serviceIds)
                if (names[id] case final name?) (id, name),
            ]..sort((a, b) => compareNames(a.$2, b.$2)),
          ),
        ],
        for (final (i, a) in draft._added.indexed)
          _EngagementLine(
            key: ValueKey('practitioner-engagement-added-$i'),
            title: engagementKindWord(l10n, a.kind),
            subtitle: lines.of(a.validFrom, a.validUntil, a.serviceIds, a.place),
            chips: [
              _PlaceChip(
                chipKey: ValueKey('practitioner-engagement-added-$i-place'),
                onPressed: () => place(a.place, (next) => draft._added[i] = a.at(next)),
              ),
            ],
            action: IconButton(
              key: ValueKey('practitioner-engagement-added-$i-remove'),
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              icon: const Icon(Icons.close),
              onPressed: () {
                draft._added.removeAt(i);
                refresh();
              },
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('practitioner-engagement-add'),
            icon: const Icon(Icons.add),
            label: Text(l10n.sessionEngagementAdd),
            onPressed: () async {
              final added = await showEngagementDialog(
                context,
                workspaceId: workspaceId,
                today: today,
                services: [
                  for (final id in given)
                    if (names[id] case final name?) (id, name),
                ]..sort((a, b) => compareNames(a.$2, b.$2)),
                check: (d) => engagementProblem(
                  d,
                  held: held,
                  ended: draft._ended,
                  others: draft._added,
                ),
              );
              if (added == null) return;
              draft._added.add(added);
              refresh();
            },
          ),
        ),
      ],
    );
  }
}

/// An engagement's dates: from-to, or since its first day; none for one whose start is not known.
String _dates(BuildContext context, DateTime? from, DateTime? until) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  return switch ((from, until)) {
    (final f?, final u?) => l10n.sessionEngagementFromTo(
      format.calendarDay(f),
      format.calendarDay(u),
    ),
    (final f?, null) => l10n.sessionEngagementSince(format.calendarDay(f)),
    _ => '',
  };
}

/// What the line of an engagement says of it, with the names of the [services] and the [rooms] by id.
class _EngagementWords {
  const _EngagementWords(this.context, {required this.services, required this.rooms});

  final BuildContext context;
  final Map<String, String> services;
  final Map<String, String> rooms;

  /// The names of [ids], in their order.
  static String _names(Set<String> ids, Map<String, String> names) =>
      ([for (final id in ids) ?names[id]]..sort(compareNames)).join(', ');

  /// The dates, then the services it covers when it names some, then its rooms and whether it has hours of its own.
  String of(DateTime? from, DateTime? until, Set<String> serviceIds, EngagementPlace place) {
    final l10n = context.l10n;
    final inRooms = _names(place.roomIds, rooms);
    return [
      _dates(context, from, until),
      _names(serviceIds, services),
      if (place.roomIds.isNotEmpty)
        if (inRooms.isEmpty) l10n.sessionEngagementOwnRooms else inRooms,
      if (place.hours.isNotEmpty) l10n.sessionEngagementOwnHours,
    ].where((part) => part.isNotEmpty).join(' · ');
  }
}

/// Opens the rooms and the hours of an engagement.
class _PlaceChip extends StatelessWidget {
  const _PlaceChip({required this.chipKey, required this.onPressed});

  /// The key of the chip, by which a recording names it.
  final Key chipKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ActionChip(
    key: chipKey,
    avatar: const Icon(Icons.meeting_room_outlined, size: 18),
    label: Text(context.l10n.sessionEngagementPlace),
    onPressed: onPressed,
  );
}

/// An engagement the practitioner keeps: its word and dates, the record it names (to whoever may read it), and its end.
class _HeldEngagement extends StatelessWidget {
  const _HeldEngagement({
    super.key,
    required this.engagement,
    required this.words,
    required this.draft,
    required this.today,
    required this.refresh,
    required this.onPlace,
  });

  final PractitionerEngagement engagement;
  final _EngagementWords words;
  final PractitionerEngagementsDraft draft;
  final DateTime today;
  final VoidCallback refresh;

  /// Opens its rooms and hours.
  final VoidCallback onPlace;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final e = engagement;
    final ending = draft._ended[e.id];
    final member = e.kind.namesMember ? e.memberId : null;
    final supplier = e.kind.namesSupplier ? e.supplierId : null;
    final supplierName = e.supplierName;
    return _EngagementLine(
      title: engagementKindWord(l10n, e.kind),
      subtitle: ending != null
          ? l10n.sessionEngagementEnds(appFormatOf(context).calendarDay(ending))
          : words.of(e.validFrom, e.validUntil, e.serviceIds, draft._placeOf(e)),
      chips: [
        // one that has ended keeps what it was given under
        if (!e.endedBy(today)) _PlaceChip(chipKey: ValueKey('practitioner-engagement-place-${e.id}'), onPressed: onPlace),
        if (member != null)
          ActionChip(
            key: ValueKey('practitioner-engagement-member-${e.id}'),
            avatar: const Icon(Icons.badge_outlined, size: 18),
            label: Text(l10n.sessionEngagementAlsoEmployee),
            onPressed: () => context.push(Routes.member(member)),
          ),
        if (supplier != null)
          ActionChip(
            key: ValueKey('practitioner-engagement-supplier-${e.id}'),
            avatar: const Icon(Icons.local_shipping_outlined, size: 18),
            label: Text(
              supplierName == null
                  ? l10n.sessionEngagementAlsoSupplier
                  : '${l10n.sessionEngagementAlsoSupplier} · $supplierName',
            ),
            // over the open practitioner: what was typed there stays
            onPressed: () => openRecordOver(
              context,
              '${Routes.moneySuppliers}/${Uri.encodeComponent(supplier)}',
            ),
          ),
      ],
      action: e.endedBy(today) || ending != null
          ? null
          : TextButton(
              key: ValueKey('practitioner-engagement-end-${e.id}'),
              onPressed: () {
                draft._end(e, today);
                refresh();
              },
              child: Text(l10n.sessionEngagementEnd),
            ),
    );
  }
}

class _EngagementLine extends StatelessWidget {
  const _EngagementLine({
    super.key,
    required this.title,
    required this.subtitle,
    required this.chips,
    this.action,
  });

  final String title;
  final String subtitle;
  final List<Widget> chips;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: subtitle.isEmpty ? null : Text(subtitle),
        trailing: action,
      ),
      if (chips.isNotEmpty) Wrap(spacing: 8, runSpacing: 4, children: chips),
    ],
  );
}
