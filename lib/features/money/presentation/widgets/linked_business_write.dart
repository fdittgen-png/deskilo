// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writing to a linked business: the door on its record and under More on a document, and the short task behind it with
// one field. The message goes to the person who agreed to the link; the conversation it opened is shown afterwards.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/conversation_address.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/linked_write_refusal.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../screens/money_view_data.dart';

/// The customer or the supplier a page is about.
typedef LinkedParty = ({String workspaceId, NewLinkedRecordKind kind, String recordId});

/// A link a message can go over, and the name of the business behind it.
typedef _WritableLink = ({String linkId, String business});

/// The confirmed link of [party]; null while there is none, while messages are switched off, or for whoever may not read
/// the link. A read that fails gives no door either: the record itself says that it failed.
_WritableLink? _writableLinkOf(WidgetRef ref, LinkedParty party) {
  if (!MoneyViewData.mayWriteToLinked(ref, party.kind)) return null;
  final (:workspaceId, :kind, :recordId) = party;
  switch (kind) {
    case NewLinkedRecordKind.customer:
      for (final l in ref.watch(billingPartyLinksProvider(workspaceId)).value ?? const <BillingPartyLink>[]) { // empty-ok: the record itself says that its link was not read; there is no door then
        if (l.subjectId == recordId && l.state == BillingPartyLinkState.confirmed) return (linkId: l.id, business: l.business);
      }
    case NewLinkedRecordKind.supplier:
      for (final l in ref.watch(partyLinksProvider((workspaceId, PartyLinkKind.supplier))).value ?? const <PartyLink>[]) { // empty-ok: as above
        if (l.subjectId == recordId && l.state == BillingPartyLinkState.confirmed) return (linkId: l.id, business: l.business);
      }
  }
  return null;
}

/// The line under More that writes about [document] to the linked business of [party]; none where there is no door.
List<PageMoreEntry> linkedWriteEntries(BuildContext context, WidgetRef ref, LinkedParty party, String document) {
  final link = _writableLinkOf(ref, party);
  if (link == null) return const [];
  return [
    PageMoreEntry(
      key: const ValueKey('linked-write-entry'),
      label: _doorWords(context.l10n, ref, link),
      onSelected: () => _writeToLinkedBusiness(context, link, document: document),
    ),
  ];
}

/// "Write to Agence Numa"; without the name while the app is being filmed.
String _doorWords(AppLocalizations l10n, WidgetRef ref, _WritableLink link) =>
    ref.watch(recordingPrivacyProvider) || link.business.isEmpty ? l10n.linkedWriteDoor : l10n.linkedWriteTo(link.business);

/// Opens the task that writes over [link], starting with [document] when it is written about one, and then the
/// conversation the message went to; [onSent] gets that conversation instead, for a page the person is not done with.
Future<void> _writeToLinkedBusiness(
  BuildContext context,
  _WritableLink link, {
  String? document,
  ValueChanged<String>? onSent,
}) async {
  final conversation = await showTask<String>(
    context,
    size: TaskSize.short,
    sessionKey: ('linked-write', link.linkId, document),
    builder: (_) => LinkedWriteTask(linkId: link.linkId, business: link.business, document: document),
  );
  if (conversation == null || !context.mounted) return;
  if (onSent != null) return onSent(conversation);
  GoRouter.of(context).go(accountConversationAddress(conversation));
}

/// Writes about [document] to the linked business of [party] and tells [onSent] the conversation it went to; null where
/// there is no door.
VoidCallback? linkedWriteAction(
  BuildContext context,
  WidgetRef ref,
  LinkedParty party, {
  required String document,
  required ValueChanged<String> onSent,
}) {
  final link = _writableLinkOf(ref, party);
  return link == null ? null : () => _writeToLinkedBusiness(context, link, document: document, onSent: onSent);
}

/// The button on the card of a linked business; nothing where there is no door.
class LinkedWriteButton extends ConsumerWidget {
  const LinkedWriteButton({super.key, required this.party});

  final LinkedParty party;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = _writableLinkOf(ref, party);
    if (link == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          key: const ValueKey('linked-write-door'),
          onPressed: () => _writeToLinkedBusiness(context, link),
          icon: const Icon(Icons.chat_outlined),
          label: Text(_doorWords(context.l10n, ref, link)),
        ),
      ),
    );
  }
}

/// The task: one field and Send. It closes with the conversation, or stays with the text and says why nothing was sent.
@visibleForTesting
class LinkedWriteTask extends ConsumerStatefulWidget {
  const LinkedWriteTask({required this.linkId, required this.business, this.document});

  final String linkId;
  final String business;
  final String? document;

  @override
  ConsumerState<LinkedWriteTask> createState() => _LinkedWriteTaskState();
}

class _LinkedWriteTaskState extends ConsumerState<LinkedWriteTask> {
  TextEditingController? _text;
  bool _busy = false;
  String? _problem;

  /// The field, starting with the document's number and the cursor behind it.
  TextEditingController _controller(AppLocalizations l10n) => _text ??= () {
    final start = switch (widget.document) {
      final document? => '${l10n.linkedWriteAbout(document)} ',
      null => '',
    };
    return TextEditingController.fromValue(
      TextEditingValue(text: start, selection: TextSelection.collapsed(offset: start.length)),
    );
  }();

  @override
  void dispose() {
    _text?.dispose();
    super.dispose();
  }

  /// Sends what is written, once: after a lost answer only the person sends it again.
  Future<void> _send() async {
    final l10n = context.l10n;
    final body = _text!.text.trim();
    if (body.isEmpty) return setState(() => _problem = l10n.linkedWriteEmpty);
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await ref.read(businessLinkCommandProvider).write(widget.linkId, body);
    if (!mounted) return;
    if (outcome case CommandDone(value: final conversation)) {
      TaskSession.maybeOf(context)?.completed();
      return Navigator.of(context).pop(conversation);
    }
    setState(() {
      _busy = false;
      _problem = _problemText(l10n, outcome);
    });
  }

  /// Why nothing was sent, or that nobody knows whether it was.
  String _problemText(AppLocalizations l10n, CommandOutcome<String> outcome) => switch (outcome) {
    CommandRefused(:final refusal) => switch (LinkedWriteRefusal.of(refusal)) {
      LinkedWriteRefusal.ended => l10n.linkedWriteEnded,
      LinkedWriteRefusal.personLeft => l10n.linkedWriteLeft,
      LinkedWriteRefusal.unreachable => l10n.linkedWriteUnreachable,
      LinkedWriteRefusal.limit => l10n.linkedWriteLimit,
      null => causeUnknown(l10n, l10n.linkedWriteFailed),
    },
    CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? l10n.linkedWriteMaybeSent,
    _ => causeUnknown(l10n, l10n.linkedWriteFailed),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TaskChoice(
      key: const ValueKey('linked-write-task'),
      title: _doorWords(l10n, ref, (linkId: widget.linkId, business: widget.business)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            key: const ValueKey('linked-write-field'),
            controller: _controller(l10n),
            label: l10n.linkedWriteField,
            autofocus: true,
            enabled: !_busy,
            minLines: 3,
            maxLines: 8,
            maxLength: TextLimits.accountMessage,
            textCapitalization: TextCapitalization.sentences,
          ),
          if (_problem case final problem?) ...[
            const FormGap.small(),
            Semantics(
              liveRegion: true,
              child: Text(
                problem,
                key: const ValueKey('linked-write-problem'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('linked-write-close'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('linked-write-send'),
          onPressed: _busy ? null : _send,
          child: Text(l10n.linkedWriteSend),
        ),
      ],
    );
  }
}
