// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- one engagement (`/money/engagements/:id`): what was ordered and
// for whom, where it stands, the steps it may take, its whole history, and the
// quote and invoices beside it with what was paid -- facts that are READ here and
// never changed by following the work. A step names the revision the engagement
// was read at; a stale one is refused and the engagement read again. A step whose
// answer never came is retried under the SAME request identity. On a large
// window it stands beside its list, which gives it the way to close; below it,
// it is a page of its own.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show CommercialSourceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/service_fulfilment.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/service_fulfilment_providers.dart';
import '../engagements/engagement_invoice_link.dart';
import '../engagements/engagement_text.dart';
import '../invoicing/invoicing_customer_actions.dart' show invoicesPath;
import '../quotes/quote_text.dart';
import '../standalone/standalone_invoice_screen.dart' show StandaloneInvoiceScreen;
import 'money_view_data.dart';

class ServiceFulfilmentScreen extends ConsumerStatefulWidget {
  const ServiceFulfilmentScreen({super.key, required this.fulfilmentId, this.onClose});

  final String fulfilmentId;

  /// Closes the engagement, when it stands beside its list.
  final VoidCallback? onClose;

  @override
  ConsumerState<ServiceFulfilmentScreen> createState() => _State();
}

class _State extends ConsumerState<ServiceFulfilmentScreen> {
  bool _busy = false;
  String? _said;

  /// The request identity of a step whose answer is not known yet, by its intent.
  final _pending = <String, String>{};

  Future<void> _step(String workspaceId, ServiceFulfilment e, FulfilmentState to, {String reason = ''}) {
    final l10n = context.l10n;
    final intent = '${e.id}|${e.revision}|${to.wire}|$reason';
    final requestId = _pending.putIfAbsent(intent, newRequestId);
    return _send(
      workspaceId,
      e.id,
      () => ref.read(serviceFulfilmentCommandProvider).step(workspaceId, e, to: to, requestId: requestId, reason: reason),
      // #4638 -- a step taken is said
      done: switch (to) {
        FulfilmentState.started => l10n.engagementSaidStarted,
        FulfilmentState.done => l10n.engagementSaidDone,
        FulfilmentState.cancelled => l10n.engagementSaidCancelled,
        FulfilmentState.ordered => engagementStateLabel(l10n, to),
      },
      // the request identity is kept for the retry of an answer that never came
      settled: () => _pending.remove(intent),
    );
  }

  /// One command on the engagement: busy while it is out; done is said, a refusal is worded under it and the
  /// engagement read again (a stale or refused step is answered by what the engagement is now), an answer that never
  /// came is said and may be asked again.
  Future<void> _send<T>(
    String workspaceId,
    String fulfilmentId,
    Future<CommandOutcome<T>> Function() send, {
    required String done,
    VoidCallback? settled,
  }) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await send();
    if (!mounted) return;
    final refusal = switch (outcome) {
      CommandRefused(refusal: Refusal(cause: final FulfilmentRefusal r)) => r,
      _ => null,
    };
    final answered = outcome is CommandDone || refusal != null;
    if (answered) {
      settled?.call();
      ref.invalidate(serviceFulfilmentProvider((workspaceId: workspaceId, fulfilmentId: fulfilmentId)));
    }
    if (outcome is CommandDone) {
      AppSnack.success(context, done);
      ref.invalidate(serviceFulfilmentsProvider(workspaceId));
    }
    setState(() {
      _busy = false;
      _said = switch (refusal) {
        final r? => engagementRefusalText(l10n, r),
        null => answered ? null : l10n.engagementUnreached,
      };
    });
  }

  Future<void> _cancel(String workspaceId, ServiceFulfilment e) async {
    final reason = await showAppDialog<String>(context: context, builder: (_) => const _ReasonDialog());
    if (reason == null || !mounted) return;
    await _step(workspaceId, e, FulfilmentState.cancelled, reason: reason);
  }

  /// #4636 -- links the invoice line the person picks; the server decides, and a lost answer is simply asked again (the
  /// same link twice is the one link).
  Future<void> _link(String workspaceId, ServiceFulfilment e) async {
    final line = await chooseLinkedLine(context, e);
    if (line == null || !mounted) return;
    await _send(
      workspaceId,
      e.id,
      () => ref
          .read(serviceFulfilmentCommandProvider)
          .linkInvoice(workspaceId, e.id, invoiceId: line.invoiceId, lineId: line.lineId),
      done: context.l10n.engagementSaidLinked,
    );
  }

  /// The engagement once it is read, for the page's title.
  ServiceFulfilment? _shown(String? workspaceId) => workspaceId == null
      ? null
      : ref.watch(serviceFulfilmentProvider((workspaceId: workspaceId, fulfilmentId: widget.fulfilmentId))).value;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canIssue = MoneyViewData.mayIssueInvoices(ref);
    // #4636 -- a direct engagement is invoiced through the standalone invoice
    final canInvoice = featureOn(ref.watch(enabledFeatureKeysProvider), 'standaloneInvoicing', byDefault: false);
    return Scaffold(
      appBar: switch (widget.onClose) {
        // beside its list, whose bar names the page and holds the help: this one only closes the engagement
        final close? => AppBar(
          automaticallyImplyLeading: false,
          actions: [CloseButton(key: const ValueKey('engagement-close'), onPressed: close)],
        ),
        null => AppBar(leading: PageBackButton.fallback(context),
          // #4638 -- the record's own line names the page. On the desk the crumbs already name the place and the heading
          // below names the engagement: the bar repeats the place, which draws nothing, so no crumb is cut for a long line.
          title: PageTitle(switch (_shown(workspace?.id)) {
            final e? when DeskPlaceLabel.of(context) == null => engagementScopeLine(context, e.scope),
            _ => l10n.engagementsTitle,
          }),
          actions: [HelpDot(l10n.engagementsTitle, anchor: MoneyHelpAnchor.moneyEngagements)],
        ),
      },
      body: workspace == null
          ? MoneyViewData.workspaceStandIn(ref)
          : AsyncReadBody(
              value: ref.watch(serviceFulfilmentProvider((workspaceId: workspace.id, fulfilmentId: widget.fulfilmentId))),
              refusal: (error) => error is FulfilmentRefusal
                  ? engagementRefusalText(l10n, error)
                  : null,
              retryKey: const ValueKey('engagement-retry'),
              onRetry: () => ref.invalidate(serviceFulfilmentProvider(
                  (workspaceId: workspace.id, fulfilmentId: widget.fulfilmentId))),
              data: (e) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
                  child: _Content(
                    workspaceId: workspace.id,
                    item: e,
                    canAct: canIssue,
                    busy: _busy,
                    said: _said,
                    onStep: (to) => to == FulfilmentState.cancelled ? _cancel(workspace.id, e) : _step(workspace.id, e, to),
                    canInvoice: canInvoice,
                    onLink: () => _link(workspace.id, e),
                  ),
                ),
              ),
            ),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({
    required this.workspaceId,
    required this.item,
    required this.canAct,
    required this.busy,
    required this.said,
    required this.onStep,
    required this.canInvoice,
    required this.onLink,
  });

  final String workspaceId;
  final ServiceFulfilment item;
  final bool canAct;
  final bool busy;
  final String? said;
  final void Function(FulfilmentState to) onStep;
  final bool canInvoice;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).value ?? const [], // empty-ok: the name only labels the engagement
    );
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text(engagementScopeLine(context, item.scope), key: const ValueKey('engagement-title'), style: theme.textTheme.titleLarge),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Text([?names[item.subjectId], engagementSourceLine(l10n, item)].join(' · ')),
        ),
        // #4636 -- the quote it comes from opens
        if (item.quote case final quote?)
          ListTile(
            key: ValueKey('engagement-quote-${quote.quoteId}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.engagementFromQuote(quote.reference ?? '')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openRecordFrom(context, Routes.moneyQuote(quote.quoteId)),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: engagementStateChip(l10n, item.state, key: const ValueKey('engagement-state')),
        ),
        if (said != null) ...[
          const FormGap(),
          Text(said!, key: const ValueKey('engagement-said'), style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (canAct && item.next.isNotEmpty) ...[
          const FormGap(),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final to in item.next)
                if (to == FulfilmentState.cancelled)
                  OutlinedButton(
                    key: ValueKey('engagement-step-${to.wire}'),
                    onPressed: busy ? null : () => onStep(to),
                    child: Text(engagementStepLabel(l10n, to)),
                  )
                else
                  FilledButton(
                    key: ValueKey('engagement-step-${to.wire}'),
                    onPressed: busy ? null : () => onStep(to),
                    child: Text(engagementStepLabel(l10n, to)),
                  ),
            ],
          ),
        ],
        const FormGap(),
        Text(l10n.settingHistory, style: theme.textTheme.titleSmall),
        for (final s in item.history)
          ListTile(
            key: ValueKey('engagement-step-row-${s.revision}'),
            dense: true,
            title: Text(engagementStateLabel(l10n, s.to)),
            subtitle: Text([engagementDate(context, s.at), if (s.reason.isNotEmpty) s.reason].join(' · ')),
          ),
        ..._billed(context),
      ],
    );
  }

  /// What the engagement is billed on, and (#4636) the acts that bill a direct one.
  List<Widget> _billed(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      const FormGap(),
      Text(l10n.engagementBilledOn, style: theme.textTheme.titleSmall),
      if (item.invoices.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Text(l10n.engagementNoInvoice, key: const ValueKey('engagement-no-invoice')),
        ),
      // #4636 -- a direct engagement is invoiced here, or linked to the invoice line that billed it
      if (canAct && item.source.origin == CommercialSourceKind.direct && item.state != FulfilmentState.cancelled)
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (canInvoice && item.invoices.isEmpty)
              FilledButton.tonal(
                key: const ValueKey('engagement-invoice-it'),
                onPressed: busy ? null : () => context.push('${Routes.invoicingStandaloneNew}?${StandaloneInvoiceScreen.engagementQuery}=${item.id}'),
                child: Text(l10n.engagementInvoiceIt),
              ),
            OutlinedButton(
              key: const ValueKey('engagement-link-invoice'),
              onPressed: busy ? null : onLink,
              child: Text(l10n.engagementLinkInvoice),
            ),
          ],
        ),
      for (final i in item.invoices) ...[
        ListTile(
          key: ValueKey('engagement-invoice-${i.invoiceId}'),
          dense: true,
          // #4636 -- the invoice opens
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('$invoicesPath/${i.invoiceId}'),
          title: Text(i.number),
          subtitle: Text(
            l10n.engagementPaidOf(engagementAmount(context, i.paidCents, i.currency), engagementAmount(context, i.totalCents, i.currency)),
          ),
        ),
        for (final c in i.corrections)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.md),
            child: Text(l10n.engagementCorrectedBy(c.number)),
          ),
      ],
    ];
  }
}

/// The reason a cancellation is asked for; it owns its field, so the field goes
/// with the dialog's own closing animation, never before it.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  /// #4637 -- what is missing, under the field; the question stays open.
  String? _missing;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.engagementCancel),
      content: AppTextField(
        key: const ValueKey('engagement-cancel-reason'),
        controller: _controller,
        label: l10n.engagementCancelReason,
        error: _missing,
        onChanged: (_) {
          if (_missing != null) setState(() => _missing = null);
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('engagement-cancel-dismiss'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('engagement-cancel-confirm'),
          onPressed: () {
            final reason = _controller.text.trim();
            if (reason.isEmpty) {
              setState(() => _missing = l10n.engagementCancelReasonMissing);
              return;
            }
            Navigator.of(context).pop(reason);
          },
          child: Text(l10n.engagementCancel),
        ),
      ],
    );
  }
}
