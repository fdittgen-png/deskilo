// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One entry for both kinds of connection: "Connect business" on a supplier or a customer asks where the other business is. On
// this server the way is the one that was there. On another server an invitation is made or opened. Where no other server can be
// reached, nobody is asked; only the server's operator reads what is missing.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/instance_providers.dart';
import '../../providers/remote_link_providers.dart';
import '../screens/money_view_data.dart';
import 'open_remote_invitation_task.dart';
import 'remote_invitation_task.dart';

/// Where the person says the other business is, and what they want to do.
enum _Where { here, invite, open }

/// Whether connections with businesses on other servers are switched on in this business.
bool otherServersOn(WidgetRef ref) => MoneyViewData.gates(ref).features.contains(WorkspaceFeature.businessesOnOtherServers);

/// The button on a supplier or a customer that has, or can have, a connection. [linkedHere] keeps its word for a
/// connection on this server; [onHere] opens the way for businesses on this server.
class ConnectBusinessButton extends ConsumerWidget {
  const ConnectBusinessButton({
    super.key,
    required this.workspaceId,
    required this.party,
    required this.linkedHere,
    required this.onHere,
  });

  final String workspaceId;
  final InvitedParty party;
  final bool linkedHere;
  final VoidCallback onHere;

  /// Asks where the other business is and goes there. [missing] says why no other server can be chosen.
  Future<void> _ask(BuildContext context, WidgetRef ref, String? missing) async {
    final where = await showTask<_Where>(
      context,
      size: TaskSize.question,
      builder: (_) => ConnectBusinessQuestion(missing: missing),
    );
    if (!context.mounted) return;
    switch (where) {
      case null:
        return;
      case _Where.here:
        onHere();
      case _Where.invite:
        await showRemoteInvitation(
          context,
          workspaceId: workspaceId,
          hint: context.l10n.otherServerInviteHint,
          make: (commands, requestId) => commands.invite(workspaceId, party.side, party.id, requestId),
        );
      case _Where.open:
        await showOpenRemoteInvitation(context, workspaceId: workspaceId, party: party);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (linkedHere) {
      return TextButton(
        key: ValueKey('connect-business-manage-${party.id}'),
        onPressed: onHere,
        child: Text(l10n.billingCustomerManage),
      );
    }
    final on = otherServersOn(ref);
    final links = on ? ref.watch(remoteLinksProvider(workspaceId)).settled : null;
    // a connection with another server is there: its own part of the page has everything
    if (links?.linkOf(party.id)?.isLive ?? false) return const SizedBox.shrink();
    final String? missing;
    if (!on || links == null || links.available || !(ref.watch(instanceResponsiblesProvider).settled?.isOperator ?? false)) {
      missing = null;
    } else {
      missing = switch (ref.watch(linkedServersProvider).settled) {
        final known? when known.ownAddress == null => l10n.otherServerNoAddress,
        _ => l10n.otherServerNoList,
      };
    }
    final asks = missing != null || (links?.available ?? false);
    return TextButton(
      key: ValueKey('connect-business-start-${party.id}'),
      onPressed: asks ? () => _ask(context, ref, missing) : onHere,
      child: Text(asks ? l10n.otherServerConnectAction : l10n.billingCustomerManage),
    );
  }
}

/// The question where the other business is.
@visibleForTesting
class ConnectBusinessQuestion extends StatelessWidget {
  const ConnectBusinessQuestion({required this.missing});

  /// What an operator still has to set; null when another server can be chosen.
  final String? missing;

  /// One way: its name, what it does, and [where] it goes.
  Widget _way(BuildContext context, _Where where, IconData icon, String title, String hint) => ListTile(
    key: ValueKey('connect-business-${where.name}'),
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(hint),
    onTap: () => Navigator.of(context).pop(where),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('connect-business'),
      title: l10n.otherServerWhere,
      help: HelpDot(l10n.otherServerWhere, anchor: MoneyHelpAnchor.moneyOtherServer),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _way(context, _Where.here, Icons.link_outlined, l10n.otherServerHere, l10n.otherServerHereHint),
          const Divider(),
          SectionHeading(l10n.otherServerThere),
          Text(missing ?? l10n.otherServerThereHint, key: const ValueKey('connect-business-there')),
          if (missing == null) ...[
            _way(context, _Where.invite, Icons.outgoing_mail, l10n.otherServerInvite, l10n.otherServerInviteHint),
            _way(context, _Where.open, Icons.mark_email_unread_outlined, l10n.otherServerOpen, l10n.otherServerOpenHint),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('connect-business-close'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
  }
}

/// The way in for an invitation somebody received, without choosing a supplier or a customer first. It is there only where
/// another server can be reached.
class OpenInvitationEntry extends ConsumerWidget {
  const OpenInvitationEntry({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!otherServersOn(ref)) return const SizedBox.shrink();
    // empty-ok: a read that failed offers nothing here; the card of the supplier or the customer says it
    if (!(ref.watch(remoteLinksProvider(workspaceId)).settled?.available ?? false)) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Text(l10n.otherServerThere, style: Theme.of(context).textTheme.titleMedium),
        Text(l10n.otherServerOpenHint),
        TextButton.icon(
          key: const ValueKey('customer-links-open-invitation'),
          onPressed: () => unawaited(showOpenRemoteInvitation(context, workspaceId: workspaceId)),
          icon: const Icon(Icons.mail_outline),
          label: Text(l10n.otherServerOpen),
        ),
      ],
    );
  }
}
