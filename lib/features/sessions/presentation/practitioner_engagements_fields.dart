// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 / #4733 -- a practitioner's engagements, in the practitioner's sheet: how the person works for the business, each
// with its dates, several at once. An engagement is ended (today) or added; both are saved with the practitioner, in one
// transaction (1172). An employee's line opens the member they are ("also an employee"), a contractor's or a supplied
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
import '../../../core/navigation/routes.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/practitioner_engagements.dart';
import '../providers/session_providers.dart';
import 'practitioner_engagement_dialog.dart';
import 'practitioner_engagement_words.dart';

/// What the sheet holds of the engagements while it is open: those it ends and those it adds. The sheet reads [changes]
/// when it saves.
class PractitionerEngagementsDraft {
  final Map<String, DateTime> _ended = {};
  final List<EngagementDraft> _added = [];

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
  });

  final String workspaceId;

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
            ),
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
    final format = appFormatOf(context);
    final now = ref.read(clockProvider).now();
    final today = DateTime(now.year, now.month, now.day);
    final stated = [
      for (final e in held)
        if (e.kind.stated) e,
    ];
    String dates(DateTime? from, DateTime? until) => switch ((from, until)) {
      (final f?, final u?) => l10n.sessionEngagementFromTo(
        format.calendarDay(f),
        format.calendarDay(u),
      ),
      (final f?, null) => l10n.sessionEngagementSince(format.calendarDay(f)),
      _ => '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stated.isEmpty && draft._added.isEmpty)
          Text(
            l10n.sessionEngagementNotStated,
            key: const ValueKey('practitioner-engagements-not-stated'),
          ),
        for (final e in stated)
          _EngagementLine(
            key: ValueKey('practitioner-engagement-${e.id}'),
            title: engagementKindWord(l10n, e.kind),
            subtitle: switch (draft._ended[e.id]) {
              final until? => l10n.sessionEngagementEnds(
                format.calendarDay(until),
              ),
              null => dates(e.validFrom, e.validUntil),
            },
            chips: [
              if (e.kind.namesMember && e.memberId != null)
                ActionChip(
                  key: ValueKey('practitioner-engagement-member-${e.id}'),
                  avatar: const Icon(Icons.badge_outlined, size: 18),
                  label: Text(l10n.sessionEngagementAlsoEmployee),
                  onPressed: () => context.push(Routes.member(e.memberId!)),
                ),
              if (e.kind.namesSupplier && e.supplierId != null)
                ActionChip(
                  key: ValueKey('practitioner-engagement-supplier-${e.id}'),
                  avatar: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: Text(
                    e.supplierName == null
                        ? l10n.sessionEngagementAlsoSupplier
                        : '${l10n.sessionEngagementAlsoSupplier} · ${e.supplierName}',
                  ),
                  onPressed: () => context.push(
                    '${Routes.moneySuppliers}/${Uri.encodeComponent(e.supplierId!)}',
                  ),
                ),
            ],
            action: e.endedBy(today) || draft._ended.containsKey(e.id)
                ? null
                : TextButton(
                    key: ValueKey('practitioner-engagement-end-${e.id}'),
                    onPressed: () {
                      // ends today, or the day after its start when it has not begun yet
                      final from = e.validFrom;
                      draft._ended[e.id] = from != null && !today.isAfter(from)
                          ? DateTime(from.year, from.month, from.day + 1)
                          : today;
                      refresh();
                    },
                    child: Text(l10n.sessionEngagementEnd),
                  ),
          ),
        for (final (i, a) in draft._added.indexed)
          _EngagementLine(
            key: ValueKey('practitioner-engagement-added-$i'),
            title: engagementKindWord(l10n, a.kind),
            subtitle: dates(a.validFrom, a.validUntil),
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
