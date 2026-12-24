// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 (CS6) -- the receipt of the sale just made, on the till's own receipt printer. The sale is final before anything
// is printed: a printer that cannot be reached says so, in words, and the receipt can be printed again (a reprint, marked
// as a copy) -- it never touches the sale. A cash drawer attached to the printer is kicked open once, with the first
// print or, when nothing prints by itself, on its own. #4481 -- in a browser the receipt goes to the print dialog as a
// PDF on the roll the setting names: the first print is the original, a later one a copy the server counts. #4373 -- a sale
// recorded offline prints too: the receipt says it was recorded offline, with its number on the till, and a print after the
// first is a copy counted on the device (the server has no receipt to count it against yet).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/pdf_print.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/counter_till.dart';
import '../domain/escpos_receipt.dart' show ReceiptPrint;
import '../domain/till_drawer.dart' show TillDrawerTransport, TillReceiptOffer;
import '../domain/till_drawer_transport.dart' show printerOpensDrawer;
import '../domain/till_offline.dart';
import '../domain/till_print_job.dart';
import '../domain/till_printer_settings.dart';
import '../providers/till_printer_providers.dart';
import '../providers/till_providers.dart';
import 'invoice_documents.dart' show developmentMark;
import 'till_printer_dialog.dart';
import 'till_receipt.dart';
import 'till_web_print.dart';

enum _Print { idle, printing, printed, failed }

class TillPrintPanel extends ConsumerStatefulWidget {
  const TillPrintPanel({super.key, required this.sold, this.cash = true, this.offer, this.drawer, this.onShare, this.customer = ''})
    : offline = null;

  /// #4373 -- the receipt of [offline], a cash sale recorded on this device while the connection was lost. The till's
  /// [offer] holds offline too; such a sale has no document to share until the server has it, so it has no [onShare].
  const TillPrintPanel.offline({super.key, required this.sold, required OfflineSale this.offline, this.offer, this.drawer})
    : cash = true,
      onShare = null,
      customer = ''; // a sale recorded offline keeps no customer

  /// #4366 -- what the till offers of the receipt: printed by itself, or not (shared or nothing); null is the device's
  /// printer setting.
  final TillReceiptOffer? offer;

  /// #4368 -- what opens the till's cash drawer; this device's printer kicks it only for the printer or none named.
  final TillDrawerTransport? drawer;

  /// Opens the receipt to be shared: called once, as the sale is made, when [offer] is to share it.
  final VoidCallback? onShare;

  /// The sale took cash: the drawer opens for it (a card sale opens no drawer).
  final bool cash;

  final TillSold sold;

  /// The sale as the device recorded it offline; null for a sale the server made.
  final OfflineSale? offline;

  /// #4583 -- the name of the member the sale was made to; empty for nobody named.
  final String customer;

  @override
  ConsumerState<TillPrintPanel> createState() => _TillPrintPanelState();
}

class _TillPrintPanelState extends ConsumerState<TillPrintPanel> {
  _Print _state = _Print.idle;

  /// How many times this receipt went to the printer: from the second on it is a copy the server counts (#4476).
  int _sent = 0;
  bool _drawerKicked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_onSale());
  }

  /// A sale was just made: print it if the till is set to, and open the drawer if one is attached.
  Future<void> _onSale() async {
    if (widget.offer == TillReceiptOffer.share && widget.onShare != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.onShare!() : null);
    }
    // a browser's print dialog is the cashier's to open: nothing prints there by itself
    if (!ref.read(tillPrinterOnProvider) || ref.read(pdfPrintAvailableProvider)) return;
    final settings = await ref.read(tillPrinterSettingsProvider.future);
    if (!mounted || !settings.configured) return;
    final printNow = switch (widget.offer) {
      TillReceiptOffer.print => true,
      TillReceiptOffer.share || TillReceiptOffer.none => false,
      null => settings.mode == TillPrintMode.always,
    };
    if (printNow) {
      await _print();
    } else if (widget.cash && printerOpensDrawer(widget.drawer, settings)) {
      await _kick(settings);
    }
  }

  Future<void> _kick(TillPrinterSettings settings) async {
    try {
      await ref.read(receiptSenderProvider(settings)).send(tillPrintJob(settings: settings, kickDrawer: true));
      _drawerKicked = true;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the cash drawer did not open', error: e, stackTrace: st);
    }
  }

  /// Prints the receipt, or a counted copy once it was printed; the sale stands whatever becomes of the paper.
  Future<void> _print() async {
    final mark = developmentMark(context, ref);
    final settings = await ref.read(tillPrinterSettingsProvider.future);
    if (!mounted) return;
    final web = ref.read(pdfPrintAvailableProvider);
    if (!web && !settings.configured) {
      await showTillPrinterDialog(context);
      return;
    }
    setState(() => _state = _Print.printing);
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final offline = widget.offline;
    int? copy;
    if (_sent > 0 && offline != null) {
      copy = _sent; // no receipt on the server yet: the device counts its copies
    } else if (_sent > 0) {
      // a print after the first is a copy: counted by the server, never numbered again (a retry after a failure too)
      final copies = ref.read(tillCopyPortProvider);
      try {
        final workspaceId = ref.read(tillBusinessProvider).id;
        copy = workspaceId.isEmpty ? null : await copies?.copy(workspaceId, requestId: newRequestId(), receiptId: widget.sold.receiptId);
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'a receipt copy was not counted', error: e, stackTrace: st);
        if (mounted) setState(() => _state = _Print.failed);
        return;
      }
      if (!mounted) return;
    }
    final business = ref.read(tillBusinessProvider);
    try {
      // B6 -- a sale the server made prints from its frozen document, through the one builder of the view, the share and
      // the copies: what the TSE signed and its QR code are on the first print too
      final receipt = offline != null
          ? offlineReceiptOf(l10n: l10n, fmt: format, till: (business: business.name, currency: widget.sold.totals.currency), sale: offline, copy: copy)
          : await _frozenReceipt(business, copy);
      if (web) {
        await printTillDocument(ref, kindId: 'till_receipt', receipt: receipt, settings: settings, watermark: mark);
      } else {
        await ref.read(receiptSenderProvider(settings)).send(tillPrintJob(receipt: receipt, settings: settings, kickDrawer: widget.cash && !_drawerKicked && printerOpensDrawer(widget.drawer, settings)));
      }
      _drawerKicked = true;
      _sent++;
      if (mounted) setState(() => _state = _Print.printed);
    } on Object catch (e, st) {
      // the printer is not the sale: the sale stands, the receipt can be printed again
      TraceLogger.instance.warn('money', 'the receipt was not printed', error: e, stackTrace: st);
      _sent++;
      if (mounted) setState(() => _state = _Print.failed);
    }
  }

  /// The receipt of the sale as its frozen document says it, named as the receipt view names it.
  Future<ReceiptPrint> _frozenReceipt(({String id, String name}) business, int? copy) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final doc = await ref.read(tillPortProvider).receipt(business.id, widget.sold.receiptId);
    if (!mounted) throw StateError('the till left before the receipt was read');
    final customer = counterReceiptMemberName(ref, business.id, doc.customerId);
    return counterReceiptPrint(l10n, format, doc, business: business.name, copy: copy, people: (
      customer: customer.isEmpty ? widget.customer : customer,
      seller: counterReceiptMemberName(ref, business.id, doc.sellerId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(tillPrinterOnProvider)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final settings = ref.watch(tillPrinterSettingsProvider).value ?? const TillPrinterSettings(); // empty-ok: no printer read yet is no printer set, and setting one up is offered
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (_state) {
            _Print.idle => settings.configured || ref.watch(pdfPrintAvailableProvider)
                ? OutlinedButton.icon(key: const ValueKey('till-print'), icon: const Icon(Icons.print_outlined), label: Text(l10n.tillPrintReceipt), onPressed: _print)
                : TextButton.icon(key: const ValueKey('till-printer-setup'), icon: const Icon(Icons.print_disabled_outlined), label: Text(l10n.tillPrinterSet), onPressed: () => showTillPrinterDialog(context)),
            _Print.printing => Text(l10n.tillPrinting, key: const ValueKey('till-printing')),
            _Print.printed => Row(
              children: [
                Expanded(child: Text(l10n.tillPrinted, key: const ValueKey('till-printed'))),
                TextButton(key: const ValueKey('till-print-copy'), onPressed: _print, child: Text(l10n.tillPrintCopy)),
              ],
            ),
            _Print.failed => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(l10n.tillNotPrinted, key: const ValueKey('till-not-printed'), style: TextStyle(color: Theme.of(context).colorScheme.error))),
                    HelpDot(l10n.tillPrinterTitle, anchor: MoneyHelpAnchor.moneyTillPrinter),
                  ],
                ),
                TextButton(key: const ValueKey('till-print-again'), onPressed: _print, child: Text(l10n.tillPrintCopy)),
              ],
            ),
          },
        ],
      ),
    );
  }
}
