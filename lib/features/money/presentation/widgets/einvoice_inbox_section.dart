// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/files/picked_file_limits.dart';
import '../../../../core/files/picked_file_read.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/einvoice_inbox.dart';
import '../../domain/einvoice_inbox.dart';
import '../../domain/einvoice_purchase_draft.dart';
import '../../domain/inbound_einvoice.dart';
import '../../domain/supplier_told.dart';
import '../../providers/einvoice_arrival_providers.dart';
import '../../providers/einvoice_inbox_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/supplier_told_providers.dart';
import 'arrived_einvoices.dart';
import 'einvoice_pdf_upload.dart';
import 'einvoice_purchase_draft_dialog.dart';
import 'linked_invoice_notes.dart';
import 'linked_invoice_open.dart';
import 'linked_invoice_words.dart';
import 'reject_on_platform_note.dart';

/// The supplier invoices that reached the space: add a UBL or CII file, or the PDF that carries one, then match each to an
/// expense that was filed, or reject it with a reason. Whoever may not decide on them reads them, without the buttons; the
/// server asks for the same rights and keeps the file.
class EInvoiceInboxSection extends ConsumerWidget {
  const EInvoiceInboxSection({required this.workspaceId, super.key});

  final String workspaceId;

  /// What the place takes: the picker's filter and the drop zone's.
  static XTypeGroup _typeGroup(BuildContext context) => XTypeGroup(
    label: context.l10n.eInvoiceUploadFileTypes,
    extensions: const ['xml', 'pdf'],
    mimeTypes: const ['application/xml', 'text/xml', 'application/pdf'],
  );

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final file = await ref.read(filePickerProvider)(_typeGroup(context));
    if (file == null || !context.mounted) return;
    await _receive(context, ref, file);
  }

  /// Receives [file], picked or dropped alike: its first bytes say whether it is a PDF, which the server reads, or an XML.
  Future<void> _receive(BuildContext context, WidgetRef ref, XFile file) async {
    if (ref.read(eInvoiceUploadRunningProvider(workspaceId))) {
      AppSnack.error(context, context.l10n.fileDropBusy);
      return;
    }
    final maxBytes =
        ref.read(pickedFileLimitProvider(PickedFileKind.supplierEInvoice));
    final bytes =
        await contentOrSay(context, readPickedBytes(file, maxBytes: maxBytes));
    if (bytes == null || !context.mounted) return;
    if (isPdfFile(bytes)) {
      await EInvoicePdfUpload(workspaceId: workspaceId, fileName: file.name, bytes: bytes).send(context, ref);
      return;
    }
    final xml = await contentOrSay(context, Future.value(pickedTextOf(bytes)));
    if (xml == null || !context.mounted) return;
    await _receiveXml(context, ref, xml);
  }

  /// Reads the invoice [xml] and stores it in the inbox.
  Future<void> _receiveXml(BuildContext context, WidgetRef ref, String xml) async {
    final l10n = context.l10n;
    ReceivedEInvoice? received;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'supplier e-invoice receive failed',
      errorText: l10n.eInvoiceInboxRefused,
      action: () async => received = await ref
          .read(eInvoiceInboxCommandProvider)
          .receive(workspaceId, xml),
    );
    if (!context.mounted) return;
    final got = received;
    if (!ok || got == null) return;
    final problem = got.problem;
    if (problem != null) {
      AppSnack.error(
        context,
        switch (problem.problem) {
          InboundEInvoiceProblem.missingField => l10n.eInvoiceInboxMissingField(problem.field),
          InboundEInvoiceProblem.unknownCurrency => l10n.eInvoiceInboxUnknownCurrency, // #4938
          InboundEInvoiceProblem.tooManyDecimals => l10n.eInvoiceInboxTooManyDecimals(problem.field),
          InboundEInvoiceProblem.notXml || InboundEInvoiceProblem.unsupportedRoot => l10n.eInvoiceInboxUnreadable,
        },
      );
      return;
    }
    final invoice = got.invoice!;
    // read before the inbox is asked again, while the names of the suppliers are at hand
    final said = ref.read(eInvoiceReceivedProvider(workspaceId))(invoice);
    ref.invalidate(eInvoiceInboxProvider(workspaceId));
    AppSnack.success(context, l10n.eInvoiceInboxAdded(said.number, said.supplier));
  }

  Future<void> _match(
    BuildContext context,
    WidgetRef ref,
    InboxDocument doc,
  ) async {
    final l10n = context.l10n;
    final command = ref.read(eInvoiceInboxCommandProvider);
    List<InboxCandidate> found = const [];
    if (!await runGuarded(
      context,
      domain: 'money',
      message: 'supplier e-invoice candidates failed',
      errorText: l10n.eInvoiceInboxRefused,
      action: () async => found = await ref.read(eInvoiceCandidatesProvider)(doc.id),
    )) {
      return;
    }
    if (!context.mounted) return;
    final chosen = await showAppDialog<InboxCandidate>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.eInvoiceInboxMatch),
        children: [
          if (found.isEmpty)
            Padding(
              padding: AppSpacing.gutterAll,
              child: Text(l10n.eInvoiceInboxNoCandidate),
            ),
          for (final c in found)
            SimpleDialogOption(
              key: ValueKey('inbox-candidate-${c.eventId}'),
              onPressed: () => Navigator.of(ctx).pop(c),
              child: Text(
                '${c.filedOn} · ${c.category}'
                '${c.note.isEmpty ? '' : ' · ${c.note}'}',
              ),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'supplier e-invoice match failed',
      errorText: l10n.eInvoiceInboxRefused,
      action: () => command.match(doc.id, chosen.eventId),
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(eInvoiceInboxProvider(workspaceId));
    AppSnack.success(context, l10n.eInvoiceInboxMatched);
  }

  Future<void> _reject(
    BuildContext context,
    WidgetRef ref,
    InboxDocument doc,
  ) async {
    final l10n = context.l10n;
    // whether it came through the platform is read now; a read that fails must not keep anybody from rejecting
    final arrived = await ref.read(eInvoiceArrivedByPlatformProvider)(workspaceId, doc.id);
    if (!context.mounted) return;
    // not known: it is refused as by an app of before, which the server tells no supplier
    bool? supplierReads;
    if (doc.isDelivered) {
      supplierReads = await ref.read(supplierToldCommandProvider).readsRefusal(doc.id);
      if (!context.mounted) return;
    }
    var typed = '';
    var ended = InboxRefusal.needsReason;
    // asked again with the reason that was typed, as long as what the supplier reads changes in between
    do {
      if (ended == InboxRefusal.changed) {
        supplierReads = await ref.read(supplierToldCommandProvider).readsRefusal(doc.id);
        if (!context.mounted) return;
      }
      final text = await showAppDialog<String>(
        context: context,
        builder: (_) => _RejectDialog(
          arrived: arrived,
          supplierReads: supplierReads ?? false,
          typed: typed,
          changed: ended == InboxRefusal.changed,
        ),
      );
      if (text == null || !context.mounted) return;
      typed = text;
      ended = InboxRefusal.needsReason;
      final ok = await runGuarded(
        context,
        domain: 'money',
        message: 'supplier e-invoice reject failed',
        errorText: l10n.eInvoiceInboxRefused,
        action: () async => ended = supplierReads == null
            ? await ref.read(eInvoiceInboxCommandProvider).reject(doc.id, typed)
                  ? InboxRefusal.done
                  : InboxRefusal.needsReason
            : await ref.read(supplierToldCommandProvider).refuse(doc.id, typed, supplierReads: supplierReads),
      );
      if (!context.mounted || !ok) return;
    } while (ended == InboxRefusal.changed);
    if (ended != InboxRefusal.done) {
      AppSnack.error(context, l10n.eInvoiceInboxReasonNeeded);
      return;
    }
    ref.invalidate(eInvoiceInboxProvider(workspaceId));
    AppSnack.success(context, l10n.eInvoiceInboxRejected);
  }

  /// #5207 -- the invoice becomes a purchase draft, linked as its evidence.
  Future<void> _draft(
    BuildContext context,
    WidgetRef ref,
    InboxDocument doc,
  ) async {
    final l10n = context.l10n;
    final created = await showInvoicePurchaseDraftDialog(
      context,
      workspaceId,
      doc,
    );
    if (created != true || !context.mounted) return;
    AppSnack.success(context, l10n.eInvoiceDraftCreated(doc.number));
  }

  String _status(BuildContext context, InboxDocument d) {
    final l10n = context.l10n;
    if (d.purchaseId != null) return l10n.eInvoiceInboxStatusDrafted;
    return switch (d.status) {
      InboxStatus.received => l10n.eInvoiceInboxStatusReceived,
      InboxStatus.matched => l10n.eInvoiceInboxStatusMatched,
      InboxStatus.rejected =>
        d.rejectReason.isEmpty
            ? l10n.eInvoiceInboxStatusRejected
            : l10n.labelWithValue(l10n.eInvoiceInboxStatusRejected, d.rejectReason),
    };
  }

  /// What the person may do with the waiting invoice [d]; matching and rejecting only where [works].
  Widget _decisions(BuildContext context, WidgetRef ref, InboxDocument d, {required bool works}) {
    final l10n = context.l10n;
    return Wrap(
      children: [
        if (ref.watch(mayCapturePurchasesProvider) && (d.isDelivered ? d.purchaseId == null : offersPurchaseDraft(d)))
          TextButton(
            key: ValueKey('inbox-draft-${d.id}'),
            onPressed: () => d.isDelivered ? LinkedInvoiceFlow(ref).open(context, workspaceId, d.id) : _draft(context, ref, d),
            child: Text(l10n.eInvoiceDraftAct),
          ),
        if (works) ...[
          TextButton(
            key: ValueKey('inbox-match-${d.id}'),
            onPressed: () => _match(context, ref, d),
            child: Text(l10n.eInvoiceInboxMatch),
          ),
          TextButton(
            key: ValueKey('inbox-reject-${d.id}'),
            onPressed: () => _reject(context, ref, d),
            child: Text(l10n.eInvoiceInboxReject),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final inbox = ref.watch(eInvoiceInboxProvider(workspaceId));
    // adding, matching and rejecting ask the server for one and the same right
    final works = ref.watch(mayFileArrivedEInvoicesProvider);
    final uploading = ref.watch(eInvoiceUploadRunningProvider(workspaceId));
    final column = Column(
      key: const ValueKey('einvoice-inbox'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.eInvoiceInboxTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        Text(
          works ? l10n.eInvoiceInboxIntro : l10n.eInvoiceInboxReadIntro,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (works) ...[
          OutlinedButton.icon(
            key: const ValueKey('inbox-add'),
            onPressed: uploading ? null : () => _add(context, ref),
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(l10n.eInvoiceInboxAdd),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (uploading) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.eInvoiceUploadReading,
                key: const ValueKey('inbox-uploading'),
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        ArrivedEInvoices(workspaceId: workspaceId),
        switch (inbox) {
          AsyncData(:final value) when value.isEmpty => Text(
            l10n.eInvoiceInboxEmpty,
            style: theme.textTheme.bodySmall,
          ),
          AsyncData(:final value) => Column(
            children: [
              for (final d in value)
                Column(
                  key: ValueKey('inbox-${d.id}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${d.supplierName} · ${d.number}'),
                      subtitle: Text(
                        factLine(l10n, [
                          // #5002 -- the day and the amount as every money page writes them
                          appFormatOf(context).isoDay(d.issueDate),
                          appFormatOf(context).moneyIn(d.currency).formatMinor(d.grossCents),
                          _status(context, d),
                          if (d.supplierNumber.isNotEmpty) l10n.eInvoiceInboxSupplierNumber(d.supplierNumber),
                          ?inboxOriginText(l10n, d),
                        ]),
                      ),
                    ),
                    if (d.status == InboxStatus.received) InboxToCheck(document: d),
                    // under the text: beside it a phone has no room for them, and the last one could not be pressed
                    if (d.status == InboxStatus.received) _decisions(context, ref, d, works: works),
                  ],
                ),
            ],
          ),
          AsyncError(:final error) => ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(eInvoiceInboxProvider(workspaceId)),
          ),
          _ => const LinearProgressIndicator(),
        },
      ],
    );
    if (!works) return column;
    // a file dropped onto the inbox is received as a picked one; another kind hears which files the inbox takes
    return FileDropZone(
      typeGroup: _typeGroup(context),
      onFile: (file) => _receive(context, ref, file),
      child: column,
    );
  }
}

/// Owns the reason's controller, so it is disposed with the dialog and not
/// while the dialog is still animating out.
class _RejectDialog extends StatefulWidget {
  const _RejectDialog({
    required this.arrived,
    required this.supplierReads,
    required this.typed,
    required this.changed,
  });

  /// Whether the invoice came through the platform: its supplier hears of the rejection only there.
  final bool arrived;

  /// Whether the linked supplier reads the reason, which is said before the button.
  final bool supplierReads;

  /// The reason that was typed before the person is asked again; empty the first time.
  final String typed;

  /// Whether the person is asked again because what the supplier reads has changed, which is said on top.
  final bool changed;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  late final _reason = TextEditingController(text: widget.typed);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.eInvoiceInboxReject),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.changed)
            Semantics(
              liveRegion: true,
              child: Text(l10n.supplierToldChanged, key: const ValueKey('inbox-reject-changed')),
            ),
          AppTextField(
            key: const ValueKey('inbox-reject-reason'),
            controller: _reason,
            label: l10n.eInvoiceInboxReason,
            autofocus: true,
            maxLength: TextLimits.einvoiceRejectReason,
          ),
          if (widget.supplierReads) Text(l10n.supplierToldBefore, key: const ValueKey('inbox-reject-supplier-reads')),
          if (widget.arrived) const RejectOnPlatformNote(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('inbox-reject-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('inbox-reject-confirm'),
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: Text(l10n.eInvoiceInboxReject),
        ),
      ],
    );
  }
}
