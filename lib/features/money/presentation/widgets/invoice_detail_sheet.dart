// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/kit/copy_value.dart';
import '../../../../core/ui/kit/desk_selection.dart';
import '../../../events/presentation/widgets/event_validation_trail.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/presentation/widgets/real_moment_line.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/invoice_detail_facts.dart';
import '../../domain/einvoice_gateway.dart';
import '../../domain/goods_delivery.dart';
import '../../domain/invoice_issuer_country.dart';
import '../../providers/money_providers.dart';
import '../dunning_hold_actions.dart';
import '../goods_delivery_section.dart';
import '../invoice_actions.dart';
import '../invoice_journey.dart';
import '../invoice_status.dart';
import '../period_label.dart';
import '../screens/money_view_data.dart';
import '../sent_invoice.dart';
import 'invoice_detail_sections.dart';
import 'invoice_journey_view.dart';
import 'invoice_payment_code_card.dart';
import 'invoice_sheet_actions.dart';
import 'linked_invoice_standing.dart';
import 'reminder_evidence_list.dart';

/// What the reader asked for after looking at an invoice. The sheet only
/// DECIDES — the screen runs the action with its own live context, so no
/// action ever depends on a sheet that is being dismissed.
enum InvoiceAction {
  quickView,
  downloadPdf,
  sharePdf,
  eInvoice,
  remind,
  markPaid,
  markErroneous,
  replace,
  // #1913 — place or release a dunning hold.
  dunningHold,
  // #3285 — the member's own next move: open where they pay.
  pay,
}

/// What the invoice sheet shows (#2494): the invoice and the facts around it
/// that the opening surface knows. One value instead of ten parameters, so a
/// surface that has less context leaves the optional ones out.
class InvoiceDetailView {
  const InvoiceDetailView({
    required this.invoice,
    required this.match,
    required this.canIssue,
    required this.isEu,
    this.reminder,
    this.replacedByNumber = '',
    this.showMemberName = false,
    this.transmission,
    this.journey,
    this.settledByNumber = '',
    this.payer = false,
  });

  final Invoice invoice;
  final InvoiceMatch? match;
  final bool canIssue;
  final bool isEu;
  final ({int count, DateTime last})? reminder;
  final String replacedByNumber;
  final bool showMemberName;

  /// The last attempt at posting this invoice to the platform (0073).
  final InvoiceTransmission? transmission;

  /// #812 — where the invoice stands and whose move it is; null while
  /// the process view is off.
  final InvoiceJourney? journey;

  /// #831 — the settlement a regrouped source went into.
  final String settledByNumber;

  /// #3285 — opened from the reader's own invoices: they are the payer.
  final bool payer;
}

/// Whether the signed-in member may issue invoices here: the right the sheet
/// takes as `canIssue` when the opening surface has no list-wide answer.
bool mayIssueInvoices(WidgetRef ref) =>
    ref.read(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);

/// READ an invoice, in the app (UX gap 0068: the archive could only hand
/// out files — seeing what was invoiced meant downloading a PDF first).
///
/// One sheet for every invoice, whichever list it was opened from: the
/// snapshot header, the positions, the balance, where the document stands
/// in its lifecycle, and every permitted action with a LABEL instead of an
/// icon crammed into a row.
/// #1217 — the sheet RUNS what its buttons ask for.
///
/// It used to pop an `InvoiceAction` and leave the caller to act on it.
/// Six surfaces opened it and three of them awaited the future and threw
/// the result away, so Download PDF, Quick view, Share PDF and
/// E-invoice were inert on the member's own Invoices tab, on an invoice
/// opened from the agenda, and on one opened from a message reference —
/// while the same buttons worked from the three admin lists.
///
/// A returned value the compiler lets you discard was the whole bug, so
/// there is no longer one to discard: the action is dispatched here,
/// once, where it cannot be forgotten.
Future<void> showInvoiceDetailSheet(
  BuildContext context, {
  required WidgetRef ref,
  required InvoiceDetailView view,
}) async {
  final invoice = view.invoice;
  final action = await showAppSheet<InvoiceAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => _InvoiceDetailBody(view: view),
  );
  if (action == null || !context.mounted) return;
  // The country comes from the workspace rather than from a parameter,
  // for the same reason the seller kind does below: six callers, six
  // chances to pass the wrong one.
  await runInvoiceAction(
    context,
    ref,
    action,
    invoice,
    countryCode: ref.read(currentWorkspaceProvider).value?.countryCode ?? '',
  );
}

/// #910 — the seller kind is READ here, not passed in. Every one of the
/// six callers forgot the flag, so an association's own app called its
/// participations "subscriptions" while the PDF beside it said
/// "participation" — the very word #870 exists to keep off the
/// document. A parameter nobody remembers is not a setting.
class _InvoiceDetailBody extends ConsumerWidget {
  const _InvoiceDetailBody({required this.view});

  final InvoiceDetailView view;

  String get settledByNumber => view.settledByNumber;
  Invoice get invoice => view.invoice;
  InvoiceMatch? get match => view.match;
  bool get canIssue => view.canIssue;

  /// The sheet answers from the live context alone (false while it is not
  /// ready); the view's value is only what the opening surface knew. #5291:
  /// of the country the invoice was issued from, never the business's
  /// current one.
  bool _liveIsEu(WidgetRef ref) =>
      watchWorkspaceIsEu(
        ref,
        invoiceIssuerCountry(invoice,
            businessCountry: ref.watch(currentWorkspaceProvider).value?.countryCode ?? ''),
      );
  ({int count, DateTime last})? get reminder => view.reminder;
  String get replacedByNumber => view.replacedByNumber;
  bool get showMemberName => view.showMemberName;
  InvoiceTransmission? get transmission => view.transmission;
  InvoiceJourney? get journey => view.journey;

  /// Every permitted action; the one the journey expects comes first.
  List<Widget> _actions(
    BuildContext context,
    InvoiceLifecycle status,
    InvoiceAction expected,
    String? heldReason,
    bool isEu,
  ) {
    final l10n = context.l10n;
          final actions = InvoiceSheetActions(
            invoice: invoice,
            heldReason: heldReason,
            canIssue: canIssue,
            isEu: isEu,
            replacedByNumber: replacedByNumber,
            onAction: (InvoiceAction a) =>
                Navigator.of(context).pop(a),
          );
          final all = actions.build(context, l10n, status, expected);
          return [
            if (_memberPays) FilledButton.icon(
              key: const ValueKey('invoice-detail-pay'),
              icon: const Icon(Icons.payments_outlined),
              label: Text(l10n.moneyPayNow),
              onPressed: () => Navigator.of(context).pop(InvoiceAction.pay),
            ),
            // The expected next move first, the rest after it.
            for (final e in all)
              if (e.$1 == expected && actions.allowed(e.$1)) e.$2,
            for (final e in all)
              if (e.$1 != expected && actions.allowed(e.$1)) e.$2,
          ];
  }

  /// #3285 — paying is the member's move: it leads, filled, in the sheet.
  bool get _memberPays => view.payer && switch (journey?.move) {
        InvoiceMove.memberPays || InvoiceMove.memberPaysRemainder => true,
        _ => false,
      };

  /// #812 — the action the journey expects from an issuer, if any.
  InvoiceAction get _expected => !canIssue
      ? InvoiceAction.downloadPdf
      : switch (journey?.move) {
          InvoiceMove.issuerMatchesPayment => InvoiceAction.markPaid,
          InvoiceMove.issuerReplaces => InvoiceAction.replace,
          InvoiceMove.memberPays ||
          InvoiceMove.memberPaysRemainder
              when journey?.reminderDue != null =>
            InvoiceAction.remind,
          _ => InvoiceAction.downloadPdf,
        };

  Widget _line(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        )),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final association = ref.watch(sellerIsAssociationProvider);
    // #1913 — an active dunning hold, for whoever issues invoices.
    final holds = canIssue ? ref.watch(dunningHoldsProvider).value : null;
    final heldReason = holds == null ? null : holds[invoice.id];
    final facts = InvoiceDetailFacts.of(invoice, match,
        canIssue: canIssue,
        showMemberName: showMemberName,
        heldReason: heldReason);
    final status = invoiceLifecycleOf(
      invoice,
      match,
      all: ref.watch(shownInvoicesProvider).settled ?? const [], // empty-ok: as the balance below
      matches: ref.watch(invoiceMatchesProvider).settled ?? const {}, // empty-ok: as the balance below
    );
    final isEu = _liveIsEu(ref);

    final sections = InvoiceDetailSections(
      invoice: invoice,
      canIssue: canIssue,
      isEu: isEu,
      reminder: reminder,
      replacedByNumber: replacedByNumber,
      transmission: transmission,
      journey: journey,
      balance: invoiceBalanceOf(invoice, match,
          all: ref.watch(shownInvoicesProvider).settled ?? const [], // empty-ok: no credit note read yet credits nothing
          matches: ref.watch(invoiceMatchesProvider).settled ?? const {}), // empty-ok: nor anything paid back
    );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            bottom: AppSpacing.xl,
          ),
          // #3611 — the record's text can be selected with a mouse.
          child: DeskSelection(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._header(context, status, facts, sections),
              RealMomentLine.invoice(workspaceId: invoice.workspaceId, id: invoice.id),
              const Divider(height: AppSpacing.xl),
              ..._snapshot(context, facts),
              if (canIssue)
                LinkedInvoiceStanding(invoice: invoice, offersOlder: true, onSend: () => Navigator.of(context).pop()),
              const Divider(height: AppSpacing.xl),

              ReminderEvidenceList(invoiceId: invoice.id),
              ...sections.amounts(context, association: association),
              // #4561 — with goods deliveries on, an issued invoice's goods leave on deliveries of their own;
              // #4859 a credit note takes nothing back to deliver
              if (canIssue && !invoice.isVoided && !invoice.isCreditNote &&
                  MoneyViewData.gates(ref).goodsDeliveryOn)
                GoodsDeliverySection(
                  workspaceId: invoice.workspaceId,
                  source: GoodsDeliverySource.invoice,
                  sourceId: invoice.id,
                  lines: goodsLinesOf(invoice.lines),
                  canDeliver: true,
                  sourceNumber: invoice.number,
                  customer: () => SentInvoice(context, ref).customerOf(invoice),
                  canTrack: MoneyViewData.gates(ref).salesOrdersOn,
                ),

              // #804 — the trail, both directions. A settlement names
              // every invoice inside it AND their positions; a settled
              // invoice names the document that now carries its balance,
              // because otherwise it just looks unpaid and unchased.
              if (facts.showSettlementTrail)
                ...sections.settlementTrail(context, association: association),
              if (facts.showFolded) _folded(context),

              ...sections.timeline(context, facts.standingMatch),
              // #841 — who released this document, in what order, and
              // when. Silent when no rule ever governed the match.
              if (match?.eventId case final eventId?)
                EventValidationTrail(eventId: eventId),
              const SizedBox(height: AppSpacing.lg),

              if (view.payer) InvoicePaymentCodeCard(invoice: invoice),
              // Every permitted action, spelled out. #812 — the one the
              // journey expects from the issuer comes FIRST and filled;
              // otherwise the PDF keeps its historical place.
              ..._actions(context, status, _expected, heldReason, isEu),
            ],
          )),
        ),
      ),
    );
  }

  /// Number, status, what the document is, its month, and the journey.
  List<Widget> _header(BuildContext context, InvoiceLifecycle status,
      InvoiceDetailFacts facts, InvoiceDetailSections sections) {
    final theme = Theme.of(context);
    return [
      // Header — number, month, status.
      Row(children: [
        Expanded(
          // #3611 — the number copies with a visible button (a mouse).
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: CopyValue(
              value: invoice.number,
              child: Text(
                invoice.number,
                key: const ValueKey('invoice-detail-number'),
                style: theme.textTheme.titleMedium?.copyWith(
                  decoration: invoice.isVoided
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
          ),
        ),
        invoiceStatusChip(context, status),
      ]),
      // #802/#804 — WHAT this document is. A subscription invoice
      // dated before the month it charges looks like a mistake
      // unless it says so; a settlement is meaningless without
      // the list of what it replaced.
      if (facts.showKindRow) sections.kindRow(context),
      _line(context, [
        invoicePeriodLabel(context, invoice),
        ?facts.client,
      ].join(' · ')),
      // #812 — the journey first: the four steps, then the move.
      if (journey case final journey?) ...[
        const SizedBox(height: AppSpacing.md),
        InvoiceJourneyBar(journey: journey),
        const SizedBox(height: AppSpacing.sm),
        InvoiceMoveLine(
          journey: journey,
          invoice: invoice,
          match: match,
          issuer: canIssue,
        ),
      ],
    ];
  }

  /// The SNAPSHOT — what the document itself says, never the live
  /// profile (0060) — and the issuer's notes on it.
  List<Widget> _snapshot(BuildContext context, InvoiceDetailFacts facts) {
    final l10n = context.l10n;
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    return [
      _line(context, [
        l10n.invoicePdfIssuedOnDate(dateFormat.format(invoice.issuedAt)),
        if (invoice.issuerName.isNotEmpty)
          l10n.invoicePdfIssuedByName(invoice.issuerName),
      ].join(' · ')),
      // #5220 -- the day it falls due, frozen at issue (#1913): the date the document prints and the list counts from
      if (invoice.dueOn case final due? when !invoice.isCreditNote && invoice.number.isNotEmpty)
        KeyedSubtree(
          key: const ValueKey('invoice-detail-due'),
          child: _line(context, l10n.financesDueOn(dateFormat.format(due))),
        ),
      // #1913 — why reminders stop, and a due date nobody agreed
      // to, said where the issuer decides.
      if (facts.heldReason case final reason?)
        _line(context,
            l10n.invoiceHeldNote(dunningHoldReasonLabel(l10n, reason))),
      if (facts.showMaturityReview) _line(context, l10n.invoiceMaturityReview),
      _line(context, l10n.labelWithValue(l10n.invoicePdfBilledTo, facts.billedTo)),
    ];
  }

  /// A settled invoice names the settlement that carries its balance.
  Widget _folded(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('invoice-detail-folded'),
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      padding: AppSpacing.mdAll,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: AppRadius.mdAll,
      ),
      child: Text(
        [
          if (settledByNumber.isNotEmpty)
            l10n.settlementFoldedIn(settledByNumber)
          else
            l10n.settlementSettledBy,
          l10n.settlementDocumentationOnly,
        ].join(' '),
        style: theme.textTheme.bodySmall,
      ),
    );
  }

}

/// #3587 — who released an invoice's payment, in what order and when: the
/// validation trail of its match, for the invoice page.
class InvoiceApprovals extends StatelessWidget {
  const InvoiceApprovals({super.key, required this.eventId});

  /// The event that governs the match.
  final String eventId;

  @override
  Widget build(BuildContext context) => EventValidationTrail(eventId: eventId);
}
