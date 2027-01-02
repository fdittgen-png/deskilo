// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Buying a place in a class from the class directory: the dialog reads the server's offer for the class and shows the
// seller, the pass and its total, the free cancellation and how long the place is held while it is paid. Bought, the
// place is held and the dialog shows the purchase to pay -- its invoice, its total and the time left -- with Pay and
// Release. A purchase still pending is read again from the server whenever the dialog opens, so it survives a reload.
// A class the person's pass already pays for is booked from here directly. A person who is no member of the business
// first confirms who the invoice names. Nothing here judges a rule: the server
// answers, the dialog says what it answered.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../money/application/refused_invoice.dart';
import '../../money/domain/late_deposits.dart' show LateDepositState;
import '../../money/domain/passes_by_activity.dart';
import '../../money/domain/withdrawal_notices.dart' show WithdrawalTerms;
import '../../money/presentation/widgets/pass_group_heading.dart';
import '../../money/presentation/widgets/refused_invoice_notice.dart';
import '../../money/presentation/widgets/withdrawal_words.dart';
import '../../profile/domain/personal_info.dart';
import '../providers/class_directory_provider.dart';
import 'class_booked_dialog.dart' show classBookedWords;
import 'class_buyer_form.dart';
import 'session_subscription_words.dart';

/// The purchase of a place in [row], over [directory]. Pops a [ClassBuyOutcome] once the class is booked directly, and
/// nothing otherwise: a held place is shown here until the person pays it ([onPay], which takes them to their invoices)
/// or releases it.
class ClassBuyDialog extends StatefulWidget {
  const ClassBuyDialog({
    super.key,
    required this.directory,
    required this.row,
    required this.format,
    required this.now,
    required this.today,
    required this.onPay,
    this.grouped,
    this.ofTheBusiness = false,
  });

  final ClassDirectory directory;
  final ClassListing row;
  final AppFormat format;

  /// The clock the time left is read against.
  final DateTime Function() now;

  /// The day of the business that sells: a membership bought starts then.
  final DateTime Function() today;

  /// Takes the person to the invoice of [purchase], to pay it through the payment path.
  final void Function(ClassPurchase purchase) onPay;

  /// The passes on offer under the activity each is for; null where the activities of the business are not known, as in
  /// the directory: the passes then stand in one list.
  final List<PassGroup<ClassPassOption>> Function(List<ClassPassOption> passes)? grouped;

  /// Whether the person who buys may change the details of the business that sells: they read which facts its invoice lacks
  /// and where to enter them. Any other buyer is told only that the business has to complete its details.
  final bool ofTheBusiness;

  @override
  State<ClassBuyDialog> createState() => _ClassBuyDialogState();
}

class _ClassBuyDialogState extends State<ClassBuyDialog> {
  ClassBuyOffer? offer;
  ClassPurchase? pending;
  String? chosen;
  String? problem;

  /// What the business's invoice was refused for, where the person who buys can enter it; else empty.
  List<String> lacking = const [];

  /// The buyer a guest confirmed here, kept so a refused purchase asks nothing twice.
  PersonalInfo? buyer;

  /// True while the server is asked something; the offer is read when the dialog opens, so it starts asking.
  bool busy = true;

  /// One request per intent: a second tap of the same purchase is answered the same; a new one after a refusal is a
  /// new request, since the server refuses one request id carrying another choice.
  String request = newRequestId();

  /// No answer came to the purchase under [request]: the server may have made it. The same purchase is then sent again
  /// under the same id, with the pass and the buyer it had, so nothing is bought twice.
  bool unanswered = false;

  @override
  void initState() {
    super.initState();
    unawaited(ask('the class purchase offer could not be read', read, started: true));
  }

  /// Runs [task] against the server, the actions held while it runs; a failure is logged as [what] and said in the
  /// dialog. [buys] is a purchase: one the server refused gets a new request id, one without an answer keeps its own and
  /// the dialog says that sending it again is safe. The task sets what
  /// it read and the one rebuild after it shows it.
  Future<void> ask(String what, Future<void> Function() task, {bool started = false, bool buys = false}) async {
    if (!started) {
      if (busy) return;
      setState(() {
        busy = true;
        problem = null;
        lacking = const [];
      });
    }
    Object? failure;
    try {
      await task();
    } on Object catch (error, st) {
      TraceLogger.instance.warn('sessions', what, error: error, stackTrace: st);
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (buys) unanswered = failure != null && writeMayBeSaved(failure, earlier: unanswered);
      if (failure == null) return;
      problem = buys && unanswered ? context.l10n.sessionBookingLost : refusal(failure);
      if (widget.ofTheBusiness) lacking = invoiceFactsMissingIn(failure);
      if (buys && !unanswered) request = newRequestId();
    });
  }

  /// Reads the offer: the passes, the person's pending purchase and their late money, as the server has them now.
  Future<void> read() async {
    final next = await widget.directory.offer(widget.row.workspace, widget.row.id);
    offer = next;
    pending = next.pending;
    chosen = next.products.firstOrNull?.id;
  }

  /// Why the server refused, in words. An invoice it could not issue (DKI01) is said of the business where the business
  /// holds it back, else of the buyer's details, which is what the person can change.
  String refusal(Object error) {
    final l10n = context.l10n;
    final invoice = refusalCodeOf(error).code == DkCode.dki01;
    if (invoice && widget.ofTheBusiness && invoiceFactsMissingIn(error).isNotEmpty) return l10n.invoiceEssentialsRefused;
    if (invoice && !widget.ofTheBusiness) {
      return invoiceHeldByBusiness(error) ? l10n.classBuyBusinessIncomplete : l10n.classBuyNotInvoiceable;
    }
    return knownRefusalText(l10n, error) ?? l10n.sessionBookingFailed;
  }

  /// Buys [pass]: a member at once, a guest once they confirmed who the invoice names. Closing that form buys nothing.
  /// A purchase without an answer is sent again as it was, and asks nothing.
  Future<void> confirm(ClassPassOption pass, ClassBuyOffer offer) async {
    if (!offer.guest) return buy(pass.id);
    if (unanswered) return buy(pass.id, buyer: buyer);
    final confirmed = await askClassBuyer(context, buyer ?? offer.buyer);
    if (confirmed == null || !mounted) return;
    buyer = confirmed;
    await buy(pass.id, buyer: confirmed);
  }

  /// Buys [product] (null books the class with what the person holds), invoiced to [buyer] when a guest
  /// named one; a membership is bought by the month, as the dialog said under it: a direct booking closes the dialog with its outcome, a held place stays shown here to be paid.
  Future<void> buy(String? product, {PersonalInfo? buyer}) => ask('a class purchase was not made', buys: true, () async {
    final outcome = await widget.directory.buy(widget.row.workspace, widget.row.id, product,
        requestId: request, buyer: buyer, monthly: offer?.products.any((p) => p.id == product && p.monthly) ?? false);
    if (!mounted) return;
    if (outcome.purchase == null) Navigator.of(context).pop(outcome);
    pending = outcome.purchase;
  });

  /// Lets the held [purchase] go before it is paid; the dialog closes once the server has let it go.
  Future<void> release(ClassPurchase purchase) => ask('a held class place could not be released', () async {
    await widget.directory.release(widget.row.workspace, purchase.id);
    if (!mounted) return;
    AppSnack.success(context, context.l10n.classBuyReleased);
    Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final material = MaterialLocalizations.of(context);
    final offer = this.offer;
    final pending = this.pending?.state == ClassPurchaseState.held ? this.pending : null;
    final chosen = offer?.products.where((p) => p.id == this.chosen).firstOrNull;
    return AlertDialog(
      key: const ValueKey('class-buy'),
      title: Text(l.classBuyTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.row.service, style: Theme.of(context).textTheme.titleMedium),
            Text(classBookedWords(context, widget.format, widget.row).when),
            if (busy && offer == null && problem == null) const Padding(padding: AppSpacing.smAll, child: LinearProgressIndicator()),
            if (offer != null) ...details(offer, pending, chosen),
            if (problem case final problem?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(problem, key: const ValueKey('class-buy-problem'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            RefusedInvoiceNotice(
              missing: lacking,
              onFilled: () => setState(() {
                lacking = const [];
                problem = null;
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('class-buy-close'), onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: Text(material.closeButtonLabel)),
        if (pending != null) ...[
          TextButton(key: const ValueKey('class-buy-release'), onPressed: busy ? null : () => unawaited(release(pending)),
              child: Text(l.classBuyRelease)),
          FilledButton(key: const ValueKey('class-buy-pay'), onPressed: busy ? null : () => pay(pending),
              child: Text(l.classBuyPay)),
        ] else if (offer?.covered ?? false)
          FilledButton(key: const ValueKey('class-buy-book'), onPressed: busy ? null : () => unawaited(buy(null)),
              child: Text(l.sessionBookingBook))
        else if (offer != null && chosen != null)
          FilledButton(key: const ValueKey('class-buy-confirm'), onPressed: busy ? null : () => unawaited(confirm(chosen, offer)),
              child: Text(l.classBuyConfirm)),
      ],
    );
  }

  void pay(ClassPurchase purchase) {
    Navigator.of(context).pop();
    widget.onPay(purchase);
  }

  /// What the offer says: the seller always; then the held place to pay, or what pays for the class, or the passes to
  /// choose from; and the person's late money last. The seller, the total and the time left are each one node a
  /// screen reader stops on.
  List<Widget> details(ClassBuyOffer offer, ClassPurchase? pending, ClassPassOption? chosen) {
    final l = context.l10n;
    final format = widget.format;
    Widget spoken(String text, String key) => Semantics(container: true, child: Text(text, key: ValueKey(key)));
    return [
      const SizedBox(height: AppSpacing.sm),
      spoken(l.classBuySeller(offer.seller), 'class-buy-seller'),
      if (pending != null) ...[
        Text(pending.product),
        spoken(l.classBuyTotal(format.money(pending.totalMinor, currency: pending.currency)), 'class-buy-total'),
        if (pending.number.isNotEmpty) Text(l.invoicePageTitle(pending.number)),
        spoken(l.classBuyHeldUntil(pending.minutesLeft(widget.now()), format.time(pending.holdUntil)), 'class-buy-time-left'),
        Text(l.classBuyCancelPolicy(offer.cancelHours)),
      ] else if (offer.covered)
        Text(l.classBuyCovered, key: const ValueKey('class-buy-covered'))
      else if (offer.products.isEmpty)
        Text(l.classBuyNoPass, key: const ValueKey('class-buy-no-pass'))
      else ...[
        const SizedBox(height: AppSpacing.sm),
        Text(l.classBuyPass, style: Theme.of(context).textTheme.labelLarge),
        ...passes(offer.products, chosen),
        if (chosen != null) spoken(l.classBuyTotal(format.money(chosen.priceMinor, currency: chosen.currency)), 'class-buy-total'),
        if (chosen != null && chosen.monthly) spoken(membershipFirstPriceText(l, format, widget.today()), 'class-buy-first-month'),
        Text(l.classBuyCancelPolicy(offer.cancelHours)),
        ...withdrawal(chosen),
        Text(l.classBuyHoldFor(offer.holdMinutes)),
      ],
      for (final late in offer.late)
        Text(l.classBuyLate(format.money(late.lateMinor, currency: late.currency), lateWord(late.lateState)),
            key: ValueKey('class-buy-late-${late.id}')),
    ];
  }

  /// The passes [offered] to choose from, [chosen] marked, under the activity each is for where that is known.
  List<Widget> passes(List<ClassPassOption> offered, ClassPassOption? chosen) => [
    for (final group in widget.grouped?.call(offered) ?? [PassGroup(PassHeading.none, offered)]) ...[
      if (passGroupTitle(context.l10n, group) case final title?) ...[
        const SizedBox(height: AppSpacing.sm),
        PassGroupHeading(title),
      ],
      Wrap(spacing: AppSpacing.sm, children: [
        for (final p in group.passes)
          ChoiceChip(
            key: ValueKey('class-buy-pass-${p.id}'),
            label: Text('${p.name} · ${price(p)}'),
            selected: p.id == chosen?.id,
            onSelected: busy || unanswered ? null : (_) => setState(() => this.chosen = p.id),
          ),
      ]),
    ],
  ];

  /// The price of [pass], a month where it is asked every month.
  String price(ClassPassOption pass) {
    final amount = widget.format.money(pass.priceMinor, currency: pass.currency);
    return pass.monthly ? context.l10n.sessionSubscriptionPrice(amount) : amount;
  }

  /// Until when a withdrawal notice could be sent for [chosen], or that none can or no period is recorded; nothing where
  /// the server says nothing.
  List<Widget> withdrawal(ClassPassOption? chosen) => [
    if (withdrawalBeforeSale(context.l10n, widget.format, chosen?.withdrawal ?? WithdrawalTerms.unnamed) case final terms?)
      Semantics(container: true, child: Text(terms, key: const ValueKey('class-buy-withdrawal'))),
  ];

  /// What the business does with money that arrived after a hold ended; an outcome this app does not know reads as
  /// not yet settled.
  String lateWord(LateDepositState state) => switch (state) {
    LateDepositState.refunded => context.l10n.classBuyLateRefunded,
    LateDepositState.keptAsCredit => context.l10n.classBuyLateKept,
    LateDepositState.open || LateDepositState.unknown => context.l10n.classBuyLateOpen,
  };
}
