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
import '../providers/session_providers.dart';
import 'practitioner_engagement_dialog.dart';
import 'practitioner_engagement_words.dart';
import 'practitioner_fee_rules.dart';

/// What the sheet holds of the engagements while it is open: those it ends and those it adds. The sheet reads [changes]
/// when it saves.
class PractitionerEngagementsDraft {
  final Map<String, DateTime> _ended = {};
  final List<EngagementDraft> _added = [];

  /// Ends [e] today, or the day after its start when it has not begun yet.
  void _end(PractitionerEngagement e, DateTime today) {
    final from = e.validFrom;
    _ended[e.id] = from != null && !today.isAfter(from)
        ? DateTime(from.year, from.month, from.day + 1)
        : today;
  }

  EngagementChanges get changes =>
      EngagementChanges(ended: {..._ended}, added: [..._added]);
}

class PractitionerEngagementsFields extends ConsumerWidget {
  const PractitionerEngagementsFields({
    super.key,
    required this.workspaceId,
    required this.practitionerId,
    required this.draft,
    required this.refresh,
    this.given = const {},
  });

  final String workspaceId;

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
            serviceNames: names,
            draft: draft,
            today: today,
            refresh: refresh,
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
            subtitle: _withServices(
              _dates(context, a.validFrom, a.validUntil),
              a.serviceIds,
              names,
            ),
            chips: const [],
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

/// [dates] followed by the names of the services an engagement covers, when it names some.
String _withServices(String dates, Set<String> ids, Map<String, String> names) {
  final named = [
    for (final id in ids) ?names[id],
  ]..sort(compareNames);
  return [
    if (dates.isNotEmpty) dates,
    if (named.isNotEmpty) named.join(', '),
  ].join(' · ');
}

/// An engagement the practitioner keeps: its word and dates, the record it names (to whoever may read it), and its end.
class _HeldEngagement extends StatelessWidget {
  const _HeldEngagement({
    super.key,
    required this.engagement,
    required this.serviceNames,
    required this.draft,
    required this.today,
    required this.refresh,
  });

  final PractitionerEngagement engagement;
  final Map<String, String> serviceNames;
  final PractitionerEngagementsDraft draft;
  final DateTime today;
  final VoidCallback refresh;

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
          : _withServices(
              _dates(context, e.validFrom, e.validUntil),
              e.serviceIds,
              serviceNames,
            ),
      chips: [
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
