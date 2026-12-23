// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5207 -- "Create the purchase" on a received supplier invoice: the draft
// it fills is shown, its supplier chosen when the inbox linked none, then
// saved and the invoice linked to it as its evidence. A refusal keeps the
// dialog; a retry sends the same request ids, so nothing is doubled.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/einvoice_purchase_draft.dart';
import '../../domain/einvoice_inbox.dart';
import '../../domain/einvoice_purchase_draft.dart';
import '../../providers/einvoice_inbox_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/recorded_inbox.dart';
import '../../providers/supplier_providers.dart';

/// Turns [document] into a purchase draft; true once it is saved and linked.
Future<bool?> showInvoicePurchaseDraftDialog(
  BuildContext context,
  String workspaceId,
  InboxDocument document,
) => showAppDialog<bool>(
  context: context,
  builder: (_) =>
      _InvoiceDraftDialog(workspaceId: workspaceId, document: document),
);

/// The sentence a refusal is said with.
String _refusalText(
  AppLocalizations l10n,
  InvoiceDraftRefusal refusal,
  InboxDocument document,
) => switch (refusal) {
  InvoiceDraftRefusal.supplierUnmapped => l10n.eInvoiceDraftSupplierUnmapped(
    document.supplierName,
  ),
  InvoiceDraftRefusal.alreadyLinked => l10n.eInvoiceDraftAlreadyLinked,
  InvoiceDraftRefusal.notOpen => l10n.eInvoiceDraftNotOpen,
};

class _InvoiceDraftDialog extends ConsumerStatefulWidget {
  const _InvoiceDraftDialog({
    required this.workspaceId,
    required this.document,
  });

  final String workspaceId;
  final InboxDocument document;

  @override
  ConsumerState<_InvoiceDraftDialog> createState() =>
      _InvoiceDraftDialogState();
}

class _InvoiceDraftDialogState extends ConsumerState<_InvoiceDraftDialog> {
  // One intent per open dialog: a retry replays both commands.
  final _attempt = InvoiceDraftAttempt();
  late String? _supplierId = widget.document.supplierId;
  InvoiceDraftRefusal? _refusal;
  String? _failure;
  var _busy = false;

  InboxDocument get _doc => widget.document;

  /// The invoice as the dialog shows it: the one it was opened with, and while the app is filmed the invented one of the
  /// inbox, or its own words invented while the inbox is read.
  InboxDocument _shownDocument() {
    final inbox = ref.watch(eInvoiceInboxProvider(widget.workspaceId)).settledRead.value;
    if (!ref.watch(recordingPrivacyProvider)) return _doc;
    return inbox?.where((d) => d.id == _doc.id).firstOrNull ?? recordingInboxDocument(_doc, const {}, const {});
  }

  /// Saves the draft and links the invoice to it; a refusal or a failure is said in the dialog.
  Future<void> _create() async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _refusal = null;
      _failure = null;
    });
    final InvoiceDraftResult result;
    try {
      // the dialog may show an invented sender: the draft is made of the invoice as it was received
      final sent = await ref.read(eInvoiceInboxAsSentProvider(widget.workspaceId).future);
      if (!mounted) return;
      result = await ref
          .read(eInvoicePurchaseDraftsProvider)
          .create(
            widget.workspaceId,
            sent.firstWhere((d) => d.id == _doc.id),
            supplierId: _supplierId,
            attempt: _attempt,
          );
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'purchase draft from a supplier invoice failed',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = l10n.eInvoiceDraftFailed;
        });
      }
      return;
    }
    if (!mounted) return;
    if (result.refusal case final refusal?) {
      setState(() {
        _busy = false;
        _refusal = refusal;
      });
      return;
    }
    ref
      ..invalidate(eInvoiceInboxProvider(widget.workspaceId))
      ..invalidate(purchasesProvider(widget.workspaceId));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final money = format.moneyIn(_doc.currency);
    final shown = _shownDocument();
    final suppliers = [
      for (final s
          in ref.watch(suppliersProvider(widget.workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
              const <Supplier>[])
        if (s.isActive) s,
    ];
    final fact = l10n.labelWithValue;
    final sentence = switch (_refusal) {
      // The supplier's own refusal is said under its field.
      InvoiceDraftRefusal.supplierUnmapped || null => _failure,
      final other => _refusalText(l10n, other, shown),
    };
    return AlertDialog(
      title: Text(l10n.eInvoiceDraftTitle(shown.number)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.eInvoiceDraftIntro, style: theme.textTheme.bodySmall),
            const FormGap(),
            if (_doc.supplierId == null) ...[
              Text(
                l10n.eInvoiceDraftNamed(shown.supplierName),
                key: const ValueKey('einvoice-draft-named'),
              ),
              const FormGap.small(),
            ],
            AppDropdownField<String?>(
              key: const ValueKey('einvoice-draft-supplier'),
              value: _supplierId,
              label: l10n.purchasesSupplier,
              error: _refusal == InvoiceDraftRefusal.supplierUnmapped
                  ? _refusalText(l10n, _refusal!, shown)
                  : null,
              items: [
                (null, l10n.purchasesNoSupplier),
                for (final s in suppliers) (s.id, '${s.number} · ${s.name}'),
                // The linked supplier while the list is read, or retired.
                if (_supplierId case final id?
                    when !suppliers.any((s) => s.id == id))
                  (id, shown.supplierName),
              ],
              // Once a draft is saved its supplier is kept: a retry links it.
              onChanged: _attempt.purchaseId != null || _busy
                  ? null
                  : (id) => setState(() => _supplierId = id),
            ),
            const FormGap(),
            Text(fact(l10n.purchasesReference, shown.number)),
            Text(
              fact(l10n.purchasesInvoiceDate, format.isoDay(_doc.issueDate)),
            ),
            if (_doc.dueDate case final due?)
              Text(fact(l10n.purchasesDueDate, format.isoDay(due))),
            if (_doc.netCents case final net?)
              Text(fact(l10n.eInvoiceDraftNet, money.formatMinor(net))),
            if (_doc.taxCents case final tax?)
              Text(fact(l10n.eInvoiceDraftTax, money.formatMinor(tax))),
            Text(
              fact(l10n.purchasesGross, money.formatMinor(_doc.grossCents)),
              key: const ValueKey('einvoice-draft-gross'),
            ),
            if (sentence != null) ...[
              const FormGap(),
              Text(
                sentence,
                key: const ValueKey('einvoice-draft-problem'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('einvoice-draft-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('einvoice-draft-create'),
          onPressed: _busy ? null : _create,
          child: Text(l10n.eInvoiceDraftCreate),
        ),
      ],
    );
  }
}
