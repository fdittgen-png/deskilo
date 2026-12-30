// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is said beside an invoice of a linked business before a person takes it over: what is to be checked, and an account the
// seller was never paid on, with the way to ask. Nothing here blocks, and nothing changes the supplier's record.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/navigation/conversation_address.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_session.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/einvoice_inbox.dart';
import '../../domain/supplier_contact.dart';
import '../../providers/supplier_contact_providers.dart';
import 'linked_business_write.dart';
import 'linked_invoice_words.dart';

/// "To check" with one sentence for each thing a person should look at; nothing where there is none.
class InboxToCheck extends StatelessWidget {
  const InboxToCheck({required this.document, super.key});

  final InboxDocument document;

  @override
  Widget build(BuildContext context) {
    if (document.checkReasons.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final dates = appFormatOf(context).dates(DateShape.date);
    final as = document.sameNumberAs;
    final differs = as == null
        ? null
        : sameNumberText(l10n, as, document.dueDate, (d) => switch (DateTime.tryParse(d)) {
            final at? => dates.format(at),
            null => d,
          });
    return Padding(
      key: ValueKey('inbox-to-check-${document.id}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.eInvoiceToCheck, style: Theme.of(context).textTheme.labelLarge),
          // two reasons a newer server gives can have the same sentence
          for (final said in {
            for (final r in document.checkReasons)
              if (r == InboxCheck.sameNumber) differs ?? inboxCheckText(l10n, r) else inboxCheckText(l10n, r),
          })
            Text(said),
        ],
      ),
    );
  }
}

/// The notes above a delivered invoice, [entry] being the invoice as the page names it: what is to be checked, and the account to
/// ask about.
class LinkedInvoiceNotes extends StatelessWidget {
  const LinkedInvoiceNotes({required this.workspaceId, required this.entry, super.key});

  final String workspaceId;
  final LinkedInvoiceEntry entry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      InboxToCheck(document: entry.document),
      LinkedInvoiceNewAccount(workspaceId: workspaceId, entry: entry),
    ],
  );
}

/// "New account. Ask Coworkonti before you pay", the account, and "Write" where there is a way to; nothing where [entry] has
/// no account to ask about. What was written goes out while the page stays as it is, with a way to the conversation.
class LinkedInvoiceNewAccount extends ConsumerStatefulWidget {
  const LinkedInvoiceNewAccount({required this.workspaceId, required this.entry, super.key});

  final String workspaceId;
  final LinkedInvoiceEntry entry;

  @override
  ConsumerState<LinkedInvoiceNewAccount> createState() => _LinkedInvoiceNewAccountState();
}

class _LinkedInvoiceNewAccountState extends ConsumerState<LinkedInvoiceNewAccount> {
  /// The conversation the question went to; null while nothing was sent from here.
  String? _conversation;

  /// Leaves for [conversation]. A task or a dialog would stay open over it, so it is closed first, and asks before typed text
  /// is lost.
  Future<void> _openConversation(String conversation) async {
    final router = GoRouter.of(context);
    if (ModalRoute.of(context) case final PopupRoute<Object?> over) {
      final session = TaskSession.maybeOf(context);
      if ((session?.changed ?? false) && !await confirmDiscardChanges(context)) return;
      if (!mounted || !over.isCurrent) return;
      session?.completed();
      Navigator.of(context).pop();
    }
    router.go(accountConversationAddress(conversation));
  }

  /// The way to the seller: the conversation of the link, else a mail to the supplier's contact, else none.
  VoidCallback? _write() {
    final LinkedInvoiceNewAccount(:workspaceId, :entry) = widget;
    final supplierId = entry.document.supplierId;
    if (supplierId == null) return null;
    final number = entry.document.number;
    final conversation = linkedWriteAction(
      context,
      ref,
      (workspaceId: workspaceId, kind: NewLinkedRecordKind.supplier, recordId: supplierId),
      document: number,
      onSent: (conversation) => setState(() => _conversation = conversation),
    );
    // the mail program would show the true address while the app is being filmed
    if (conversation != null || ref.watch(recordingPrivacyProvider)) return conversation;
    final contacts = ref
        .watch(supplierContactsProvider((workspaceId: workspaceId, supplierId: supplierId)))
        .shownRead(keep: ref.watch(keepsShownPeopleProvider))
        .value ?? const <SupplierContact>[]; // empty-ok: without the contacts there is no door, and the note says whom to ask
    final reached = contacts.where((c) => !c.retired && c.email.trim().isNotEmpty);
    final to = (reached.where((c) => c.preferred).firstOrNull ?? reached.firstOrNull)?.email.trim();
    if (to == null) return null;
    final subject = Uri.encodeComponent(linkedInvoiceTitle(context.l10n, entry));
    return () => unawaited(ref.read(linkLauncherProvider)(Uri(scheme: 'mailto', path: to, query: 'subject=$subject')));
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    if (entry.accountsToAsk.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final write = _write();
    return Padding(
      key: const ValueKey('linked-invoice-new-account'),
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.linkedInvoiceNewAccount(entry.seller), style: Theme.of(context).textTheme.labelLarge),
          for (final a in entry.accountsToAsk) Text(a.bankCode.isEmpty ? a.account : '${a.account} · ${a.bankCode}'),
          if (_conversation case final sent?) ...[
            Semantics(liveRegion: true, child: Text(l10n.linkedWriteSent)),
            TextButton.icon(
              key: const ValueKey('linked-invoice-conversation'),
              onPressed: () => unawaited(_openConversation(sent)),
              icon: const Icon(Icons.chat_outlined),
              label: Text(l10n.linkedWriteConversation),
            ),
          ] else if (write != null)
            TextButton.icon(
              key: const ValueKey('linked-invoice-write'),
              onPressed: write,
              icon: const Icon(Icons.chat_outlined),
              label: Text(l10n.linkedWriteDoor),
            ),
        ],
      ),
    );
  }
}
