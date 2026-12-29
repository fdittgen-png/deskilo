// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/form_commit_controls.dart';
import '../../domain/party_link.dart';
import '../../providers/supplier_told_providers.dart';
import '../orders/counterpart_answer.dart';
import '../screens/money_view_data.dart';

/// The switch at a confirmed link with a supplier: this supplier is told when an invoice is refused, and whether it was
/// opened. Whoever does not answer the inbox of bills reads it only. A business without the page where invoices are refused is
/// shown it only while it is on, to switch it off.
class LinkRefusalToldRow extends ConsumerWidget {
  /// For the own [link] of [workspaceId], whose supplier is shown as [name].
  const LinkRefusalToldRow({required this.workspaceId, required this.link, required this.name, super.key});

  final String workspaceId;
  final PartyLink link;
  final String name;

  /// Saves [on] and reads the links again; what was refused, in words, or null when it is saved.
  Future<String?> _save(BuildContext context, WidgetRef ref, {required bool on}) async {
    final l10n = context.l10n;
    final saves = SavedTables(ref, const ['party_links']);
    final outcome = await ref.read(supplierToldCommandProvider).setTold(workspaceId, link.id, on: on);
    // after a refusal too: the link may have ended
    await saves.readAgain();
    return counterpartSaid(l10n, outcome);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final told = link.told;
    if (told == null || (!told.on && !MoneyViewData.gates(ref).invoiceInboxOn)) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: AppCommitSwitchRow(
            key: const ValueKey('link-refusal-told'),
            title: l10n.supplierToldSwitch(name),
            subtitle: [l10n.supplierToldHint(name), if (!told.maySet) l10n.supplierToldNotYours].join('\n'),
            value: told.on,
            onCommit: told.maySet ? (next) => _save(context, ref, on: next) : null,
          ),
        ),
        HelpDot(l10n.helpTopicSupplierTold, anchor: MoneyHelpAnchor.moneyPurchasesRefusal),
      ],
    );
  }
}
