// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The connection with a business on another server, on the supplier or the customer it belongs to: where it stands in plain
// words, a message that did not arrive, an open invitation, and what the person can do: agree, pause, go on, renew the keys,
// end. Pausing and ending stay possible after the function was switched off.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/remote_link_commands.dart';
import '../../providers/remote_link_providers.dart';
import 'agree_remote_link_task.dart';
import 'connect_business.dart';
import 'open_remote_invitation_task.dart' show InvitedParty;
import 'remote_invitation_task.dart';
import 'remote_link_words.dart';

/// Whether the record [partyId] has a connection with a business on another server, or an open invitation to one: then the
/// page does not say beside it that the record is linked to no business.
bool remoteLinkShown(WidgetRef ref, String workspaceId, String partyId) {
  // empty-ok: a read that failed is said by the section itself
  final links = ref.watch(remoteLinksProvider(workspaceId)).settled;
  return (links?.linkOf(partyId)?.isLive ?? false) || links?.invitationOf(partyId) != null;
}

/// Asks once whether [link] ends and says what stops then; true when the person wants it.
@visibleForTesting
Future<bool> showEndRemoteLink(BuildContext context, RemoteLink link) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (ask) => AlertDialog(
      key: const ValueKey('remote-link-end-ask'),
      title: Text(l10n.otherServerEnd),
      // the question names the business: it closes when the filming of the app begins or ends, and is asked again
      content: Consumer(
        builder: (_, ref, _) {
          ref.listen(recordingPrivacyProvider, (_, _) => Navigator.of(ask).pop(false));
          return Text(l10n.otherServerEndAsk(link.business.name ?? link.business.serverName));
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('remote-link-end-cancel'),
          onPressed: () => Navigator.of(ask).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('remote-link-end-confirm'),
          onPressed: () => Navigator.of(ask).pop(true),
          child: Text(l10n.otherServerEnd),
        ),
      ],
    ),
  );
  return sure ?? false;
}

/// What stands between this business and [party] on another server. Nothing when there is nothing.
class RemoteLinkSection extends ConsumerStatefulWidget {
  const RemoteLinkSection({super.key, required this.workspaceId, required this.party});

  final String workspaceId;
  final InvitedParty party;

  @override
  ConsumerState<RemoteLinkSection> createState() => _RemoteLinkSectionState();
}

class _RemoteLinkSectionState extends ConsumerState<RemoteLinkSection> {
  bool _busy = false;
  String? _problem;

  /// Does [act] and reads the connections again; what was refused is said here.
  Future<void> _run(Future<CommandOutcome<void>> Function(RemoteLinkCommands commands) act) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await act(ref.read(remoteLinkCommandProvider));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = remoteLinkProblem(context.l10n, outcome);
    });
    unawaited(savedTo(ref, const ['remote_business_links']));
  }

  /// Asks once, says what stops, and ends [link].
  Future<void> _end(RemoteLink link) async {
    if (await showEndRemoteLink(context, link) && mounted) await _run((c) => c.set(link.id, RemoteLinkWish.ended));
  }

  /// Opens a new invitation: for the keys of [link], or for the record itself.
  Future<void> _invite(RemoteLink? link) => showRemoteInvitation(
    context,
    workspaceId: widget.workspaceId,
    hint: link == null ? context.l10n.otherServerInviteHint : context.l10n.otherServerRenewHint,
    make: (commands, requestId) => link == null
        ? commands.invite(widget.workspaceId, widget.party.side, widget.party.id, requestId)
        : commands.renew(link.id, requestId),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(remoteLinksProvider(widget.workspaceId));
    final on = otherServersOn(ref);
    final links = read.settled;
    if (links == null) {
      if (!on || !read.hasError) return const SizedBox.shrink();
      return ReadFailureBanner(
        error: read.error!,
        retryKey: const ValueKey('remote-link-retry'),
        onRetry: () => ref.invalidate(remoteLinksProvider(widget.workspaceId)),
        refusal: knownRefusalText(l10n, read.error!),
      );
    }
    final link = links.linkOf(widget.party.id);
    final invitation = links.invitationOf(widget.party.id);
    if (link == null && invitation == null) return const SizedBox.shrink();
    final date = personalFormatOf(context).dates(DateShape.date);
    return Column(
      key: ValueKey('remote-link-${widget.party.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (link != null) ..._link(context, link, links, on: on),
        if (invitation != null) ...[
          const FormGap.small(),
          Text(
            l10n.otherServerInvitationOpen(date.format(invitation.expiresAt)),
            key: const ValueKey('remote-invitation-open'),
          ),
          _buttons([
            _button('remote-invitation-withdraw', l10n.otherServerWithdraw, () => _run((c) => c.withdraw(invitation.linkId))),
            if (on) _button('remote-invitation-again', l10n.otherServerInvitationNew, () => _invite(invitation.renews ? link : null)),
          ]),
        ],
        if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-link-problem')),
      ],
    );
  }

  /// Where [link] stands and what can be done with it.
  List<Widget> _link(BuildContext context, RemoteLink link, RemoteLinks links, {required bool on}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final paused = link.state == RemoteLinkState.pausedUs;
    return [
      Text(
        link.isLive && link.needsInvitation ? l10n.partnerNeedsInvitation : remoteLinkStateText(l10n, link.state),
        key: const ValueKey('remote-link-state'),
        style: theme.textTheme.titleMedium,
      ),
      Text([?link.business.name, link.business.serverName].join(' · '), key: const ValueKey('remote-link-business')),
      if (link.isLive) ..._news(context, link),
      if (link.isLive)
        _buttons([
          if (link.waitsForUs && on)
            FilledButton(
              key: const ValueKey('remote-link-look'),
              onPressed: _busy
                  ? null
                  : () => showAgreeRemoteLink(
                      context,
                      workspaceId: widget.workspaceId,
                      link: link,
                      mayAgree: links.mayAgree,
                    ),
              child: Text(l10n.otherServerLook),
            ),
          if (link.isAgreed && !link.needsInvitation)
            _button(
              paused ? 'remote-link-resume' : 'remote-link-pause',
              paused ? l10n.otherServerResume : l10n.otherServerPause,
              () => _run((c) => c.set(link.id, paused ? RemoteLinkWish.active : RemoteLinkWish.paused)),
            ),
          if ((link.isAgreed || link.needsInvitation) && on) _button('remote-link-renew', l10n.otherServerRenew, () => _invite(link)),
          _button('remote-link-end', l10n.otherServerEnd, () => _end(link)),
        ]),
    ];
  }

  /// What is to be known of [link] while it lasts: no keys on this side after a move, where the other business is now, new keys that
  /// wait, a message that did not arrive.
  List<Widget> _news(BuildContext context, RemoteLink link) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      if (link.needsInvitation && link.renewal == null) ...[
        const FormGap.small(),
        Text(l10n.partnerNeedsInvitationDo, key: const ValueKey('remote-link-needs-invitation')),
      ],
      // the address is there to be read and compared, never to be opened
      if (link.movedTo case final address?) ...[
        const FormGap.small(),
        Text(
          l10n.partnerMovedSays(link.business.name ?? link.business.serverName, address),
          key: const ValueKey('remote-link-moved'),
          style: theme.textTheme.titleSmall,
        ),
        Text(l10n.partnerMovedOrdersWait),
      ],
      if (link.renewal case final renewal?) ...[
        const FormGap.small(),
        Text(
          renewal.waitsForUs ? l10n.otherServerRenewUs : l10n.otherServerRenewThem,
          key: const ValueKey('remote-link-renewal'),
        ),
      ],
      if (link.attention case final trouble? when link.movedTo == null) ...[
        const FormGap.small(),
        Text(
          l10n.otherServerNotArrived,
          key: const ValueKey('remote-link-attention'),
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.error),
        ),
        Text(remoteLinkAttentionText(l10n, trouble)),
      ],
    ];
  }

  /// The buttons side by side, under each other where there is no room.
  Widget _buttons(List<Widget> buttons) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: buttons),
  );

  /// One step a person can take, off while another runs.
  Widget _button(String key, String label, VoidCallback act) =>
      OutlinedButton(key: ValueKey(key), onPressed: _busy ? null : act, child: Text(label));
}
