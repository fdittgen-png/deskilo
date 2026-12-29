// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../application/counterpart_commands.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../orders/counterpart_answer.dart';
import '../orders/link_limit_sheet.dart';
import '../orders/link_limit_words.dart';
import '../screens/money_view_data.dart';
import 'billing_party_link_texts.dart';

/// The switch at a confirmed link: what the linked business sends about orders is taken over by itself. Shown to
/// whoever writes these orders. Where linked orders are switched off it shows only while it is on, to switch it off.
class LinkAutoAcceptRow extends ConsumerWidget {
  /// For the own link [linkId] to the business called [business], held by the open business as [side]; [subjectId] is
  /// the supplier or the customer of the link, and [auto] says since when it is on.
  const LinkAutoAcceptRow({
    required this.workspaceId,
    required this.linkId,
    required this.side,
    required this.subjectId,
    required this.business,
    required this.auto,
    super.key,
  });

  final String workspaceId;
  final String linkId;
  final CounterpartSide side;
  final String subjectId;
  final String business;

  /// Null while it is off.
  final LinkAutoAccept? auto;

  /// Saves [on] and reads the links again; what was refused, in words, or null when it is saved.
  Future<String?> _save(BuildContext context, WidgetRef ref, {required bool on}) =>
      _run(context, ref, (commands) => commands.setAutoAccept(workspaceId, linkId, on: on));

  /// Runs [command] and reads the links again; what was refused, in words, or null when it is done.
  Future<String?> _run(
    BuildContext context,
    WidgetRef ref,
    Future<CommandOutcome<Object?>> Function(CounterpartCommands commands) command,
  ) async {
    final l10n = context.l10n;
    final saves = SavedTables(ref, [
      switch (side) {
        CounterpartSide.seller => 'billing_party_links',
        CounterpartSide.buyer => 'party_links',
      },
    ]);
    final outcome = await command(ref.read(counterpartCommandProvider));
    // after a refusal too: the link may have ended
    await saves.readAgain();
    return counterpartSaid(l10n, outcome);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (l10n, on) = (context.l10n, auto);
    final exchanges = MoneyViewData.gates(ref).linkedOrdersOn;
    final may = switch (side) {
      CounterpartSide.seller => MoneyViewData.mayIssueInvoices(ref),
      CounterpartSide.buyer => MoneyViewData.mayManagePurchases(ref),
    };
    if (!may || (!exchanges && on == null)) return const SizedBox.shrink();
    final name = filmedName(ref, subjectId, business);
    final switchRow = Row(
      children: [
        Expanded(
          child: AppCommitSwitchRow(
            key: const ValueKey('link-auto-accept'),
            title: l10n.linkAutoAccept(name),
            subtitle: [
              if (on != null) _since(context, ref, on),
              if (exchanges) l10n.linkAutoAcceptHint(name) else l10n.linkAutoAcceptResting,
            ].join('\n'),
            value: on != null,
            onCommit: (next) => _save(context, ref, on: next),
          ),
        ),
        HelpDot(l10n.linkAutoAccept(name), anchor: MoneyHelpAnchor.moneyOrdersAutomatic),
      ],
    );
    if (on == null) return switchRow;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [switchRow, ..._limit(context, ref, on.limit, notice: on.notice)]);
  }

  /// Up to where changes are taken over and the way to set it, below the switch while it is on. With [notice] it says first
  /// that changes ask since the limit came, until somebody confirms that or sets a limit.
  List<Widget> _limit(BuildContext context, WidgetRef ref, LinkAutoLimit limit, {required bool notice}) {
    final l10n = context.l10n;
    return [
      if (notice) Text(l10n.linkAutoLimitNotice(appFormatOf(context).ratePercent(0)), key: const ValueKey('link-limit-notice')),
      Text(
        limit.isEmpty ? l10n.linkAutoLimitNone : l10n.linkAutoLimitSome(linkLimitWords(l10n, appFormatOf(context), limit)),
        key: const ValueKey('link-limit'),
      ),
      Wrap(
        children: [
          TextButton(
            key: const ValueKey('link-limit-set'),
            onPressed: () => askLinkLimit(
              context,
              limit: limit,
              save: (next) => _run(context, ref, (commands) => commands.setAutoLimit(workspaceId, linkId, next)),
            ),
            child: Text(l10n.linkAutoLimitSet),
          ),
          if (notice)
            TextButton(
              key: const ValueKey('link-limit-seen'),
              onPressed: () => _run(context, ref, (commands) => commands.confirmAutoLimit(workspaceId, linkId)),
              child: Text(l10n.linkAutoLimitSeen),
            ),
        ],
      ),
    ];
  }

  /// Since when it is [on], and by whom where that person is still known.
  String _since(BuildContext context, WidgetRef ref, LinkAutoAccept on) {
    final day = personalFormatOf(context).dates(DateShape.date).format(on.since);
    final person = filmedName(ref, on.by, on.by);
    return person.isEmpty ? context.l10n.linkAutoAcceptSince(day) : context.l10n.linkAutoAcceptSinceBy(day, person);
  }
}
