// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One supplier's fees for one month: the statement with its lines, what is still to settle, how it is owed, and what the
// person does with it. A command that finds the statement changed reads it again and says what changed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../money/domain/purchase.dart' show PurchaseSummary;
import '../../money/providers/business_day_provider.dart' show businessDayProvider;
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myPermissionsProvider;
import '../application/session_fee_commands.dart';
import '../domain/session_fee_changes.dart';
import '../domain/session_fee_worth.dart';
import '../providers/session_fee_providers.dart';
import 'session_fee_document.dart';
import 'session_fee_line_sheets.dart';
import 'session_fee_moved.dart';
import 'session_fee_questions.dart';
import 'session_fee_settle_list.dart';
import 'session_fee_statement_lines.dart';
import 'session_fee_statements_screen.dart' show feeMonthOf;
import 'session_fee_words.dart';
import 'session_fee_worth_changed.dart';

/// `/money/fee-statements/:supplierId`, for the month [month] lies in, or the last that is over.
class SessionFeeStatementScreen extends ConsumerWidget {
  const SessionFeeStatementScreen({super.key, required this.supplierId, required this.month});

  final String supplierId;
  final DateTime? month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = feeMonthOf(this.month, ref.watch(businessDayProvider));
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null) {
      return Scaffold(appBar: pageBar(context, title: l10n.sessionFeesTitle));
    }
    final key = (workspaceId: workspaceId, supplierId: supplierId);
    final read = ref.watch(supplierFeesProvider(key)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final name = read.value?.suppliers.where((s) => s.id == supplierId).firstOrNull?.name;
    final monthName = appFormatOf(context).dates(DateShape.monthYear).format(month);
    return Scaffold(
      appBar: pageBar(
        context,
        title: name == null ? l10n.sessionFeesTitle : l10n.sessionFeeStatementTitle(name, monthName),
        actions: [HelpDot(l10n.sessionFeesTitle, anchor: HelpAnchor.sessionFees)],
      ),
      body: AsyncReadBody<FeeStatementsRead>(
        value: read,
        onRetry: () => ref.invalidate(supplierFeesProvider(key)),
        data: (fees) => _FeeStatementBody(workspaceId: workspaceId, supplierId: supplierId, month: month, fees: fees),
      ),
    );
  }
}

/// The statement of the month among [fees], every statement of the supplier.
class _FeeStatementBody extends ConsumerStatefulWidget {
  const _FeeStatementBody({
    required this.workspaceId,
    required this.supplierId,
    required this.month,
    required this.fees,
  });

  final String workspaceId;
  final String supplierId;
  final DateTime month;
  final FeeStatementsRead fees;

  @override
  ConsumerState<_FeeStatementBody> createState() => _FeeStatementBodyState();
}

class _FeeStatementBodyState extends ConsumerState<_FeeStatementBody> {
  /// What changed under the person, until the next command is done.
  FeeStatementChanges? _moved;
  bool _busy = false;

  SessionFeeCommands get _commands => ref.read(sessionFeeCommandsProvider);

  SessionFeeStatement? _in(FeeStatementsRead fees) =>
      fees.statements.where((s) => s.periodStart == widget.month).firstOrNull;

  /// The statement as it was last read, which is the one a sheet left open writes on.
  SessionFeeStatement? get _statement => _in(widget.fees);

  /// The statement of the last read that ended, which a sheet may ask for before the page is drawn again.
  SessionFeeStatement? get _latest => _in(
    ref
            .read(supplierFeesProvider((workspaceId: widget.workspaceId, supplierId: widget.supplierId)))
            .settled ??
        widget.fees,
  );

  /// Opens the correction that takes [change] over, filled in with what the statement read last says of it.
  Future<void> _takeOver(FeeWorthChange change, String currency) => showFeeCorrectionSheet(
    context,
    currency: currency,
    confirmed: const [],
    write: _write,
    moved: () => _moved,
    taken: () => _latest?.worthChanged.where((c) => c.lineId == change.lineId).firstOrNull,
  );

  /// Reads the statement again, a proposed one brought to what the sessions and the fees say now, and answers it.
  Future<SessionFeeStatement?> _reread() async {
    if (_statement case SessionFeeStatement(confirmed: false)) {
      // a refusal here changes nothing: what is read next is still what the server holds
      await _commands.propose(widget.workspaceId, supplierId: widget.supplierId, month: widget.month);
    }
    if (!mounted) return null;
    refreshFees(ref.invalidate, widget.workspaceId);
    final fees = await ref.read(
      supplierFeesProvider((workspaceId: widget.workspaceId, supplierId: widget.supplierId)).future,
    );
    return _in(fees);
  }

  /// Runs [send], first without a difference and, once the person accepted one, with it. Answers what a sheet says when it
  /// was not done, or null.
  Future<String?> _run(Future<FeeOutcome<FeeAnswer>> Function(int? accepted) send) async {
    final before = _statement;
    setState(() => _busy = true);
    try {
      var outcome = await send(null);
      while (outcome is FeeDone<FeeAnswer> && outcome.answer.difference != null) {
        final difference = outcome.answer.difference!;
        if (!mounted || !await showFeeDifferenceQuestion(context, difference)) {
          return null;
        }
        outcome = await send(difference.differenceMinor);
      }
      if (!mounted) return null;
      final l10n = context.l10n;
      switch (outcome) {
        case FeeDone():
          setState(() => _moved = null);
          refreshFees(ref.invalidate, widget.workspaceId);
          return null;
        case FeeMoved():
          final after = await _reread();
          if (before == null || after == null || !mounted) {
            return l10n.sessionFeeUnanswered;
          }
          final changes = FeeStatementChanges.between(before, after);
          setState(() => _moved = changes);
          return l10n.sessionFeeMovedShort;
        case FeeRefused() || FeeLost():
          refreshFees(ref.invalidate, widget.workspaceId);
          return feeOutcomeText(l10n, outcome);
      }
    } on Object catch (e, st) {
      // only the reading again throws: the page shows that failure itself
      TraceLogger.instance.warn('sessions', 'a fee statement could not be read again', error: e, stackTrace: st);
      return mounted ? feeErrorText(context.l10n, e) : null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Runs [send] from a button of the page, which says what was not done in a notice.
  Future<void> _act(Future<FeeOutcome<FeeAnswer>> Function(int? accepted) send) async {
    final text = await _run(send);
    if (text != null && mounted) AppSnack.error(context, text);
  }

  Future<void> _propose() =>
      _act((_) => _commands.propose(widget.workspaceId, supplierId: widget.supplierId, month: widget.month));

  /// Sends a line written on a sheet, on the statement as it stands when it is sent.
  Future<String?> _write(FeeLineChange change) =>
      _run((_) => _commands.changeLine(widget.workspaceId, _latest!, change));

  /// Asks before confirming, then confirms or links an invoice first.
  Future<void> _confirm(SessionFeeStatement s, {required bool makesBill, required List<PurchaseSummary>? bills}) async {
    final answer = await showFeeConfirmQuestion(context, statement: s, makesBill: makesBill, unlinked: bills?.length);
    if (!mounted) return;
    switch (answer) {
      case FeeConfirmAnswer.confirm:
        await _act(
          (accepted) => _commands.confirm(
            widget.workspaceId,
            s,
            leaveOpen: s.toSettle.isNotEmpty,
            acceptDifferenceMinor: accepted,
          ),
        );
      case FeeConfirmAnswer.linkFirst:
        await _link(s, bills ?? const []);
      case null:
    }
  }

  /// Asks which of [bills] is the invoice, and links it.
  Future<void> _link(SessionFeeStatement s, List<PurchaseSummary> bills) async {
    final id = await showFeeInvoiceChoice(context, bills);
    if (id == null || !mounted) return;
    await _act((accepted) => _commands.linkInvoice(widget.workspaceId, s, id, acceptDifferenceMinor: accepted));
  }

  /// Opens the bill on its own page, and reads the statement again on the way back.
  Future<void> _openBill(String purchaseId) async {
    await visitRecordOver(context, '${Routes.moneyPurchases}/doc/${Uri.encodeComponent(purchaseId)}');
    if (mounted) refreshFees(ref.invalidate, widget.workspaceId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = _statement;
    if (s == null) {
      final month = appFormatOf(context).dates(DateShape.monthYear).format(widget.month);
      return SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: Column(
          key: const ValueKey('fee-none-yet'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sessionFeeNoneYet(month)),
            const FormGap(),
            FilledButton(
              key: const ValueKey('fee-propose'),
              onPressed: _busy ? null : _propose,
              child: Text(l10n.sessionFeePropose),
            ),
          ],
        ),
      );
    }
    final makes = ref.watch(feeMakesBillProvider(widget.workspaceId));
    final rights = ref.watch(myPermissionsProvider);
    final key = (workspaceId: widget.workspaceId, supplierId: widget.supplierId, from: widget.month);
    final bills = ref.watch(unlinkedFeeBillsProvider(key));
    final free = bills.value;
    final makesBill = makes.value;
    final lines = SessionFeeLines(
      lines: s.lines,
      currency: s.currency,
      totalMinor: s.totalMinor,
      onTakeBack: s.confirmed || _busy
          ? null
          : (line) => unawaited(_act((_) => _commands.changeLine(widget.workspaceId, s, LineTakenBack(line.id)))),
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!s.confirmed) ...[_acts(s, makesBill: makesBill, bills: bills), const FormGap()],
        if (makes.hasError)
          ReadFailureBanner(
            error: makes.error!,
            onRetry: () => ref.invalidate(feeMakesBillProvider(widget.workspaceId)),
          ),
        if (bills.hasError)
          ReadFailureBanner(
            error: bills.error!,
            retryKey: const ValueKey('fee-bills-retry'),
            onRetry: () => refreshFees(ref.invalidate, widget.workspaceId),
          ),
        SessionFeeDocument(
          statement: s,
          unlinked: free?.length ?? 0,
          onLink: _busy || free == null ? null : () => _link(s, free),
          onOpenBill: _openBill,
          mayWithdraw: rights.isEmpty ? null : rights.contains(WorkspacePermission.approveExpenses), // empty while it is read
          onMakeAgain: makesBill != true || _busy
              ? null
              : () => _act((_) => _commands.confirm(widget.workspaceId, s, replaceRejected: true)),
        ),
        if (s.worthChanged.isNotEmpty) ...[
          const FormGap.large(),
          SessionFeeWorthChanged(
            changes: s.worthChanged,
            currency: s.currency,
            onTake: _busy ? null : (change) => _takeOver(change, s.currency),
          ),
        ],
        if (s.toSettle.isNotEmpty) ...[
          const FormGap.large(),
          SessionFeeSettleList(
            workspaceId: widget.workspaceId,
            currency: s.currency,
            sessions: s.toSettle,
            onSettled: () async {
              if (mounted) {
                await _act(
                  (_) => _commands.propose(widget.workspaceId, supplierId: widget.supplierId, month: widget.month),
                );
              }
            },
          ),
        ],
      ],
    );
    return SingleChildScrollView(
      padding: AppSpacing.gutterAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_moved case final moved?) ...[
            FeeMovedBanner(key: const ValueKey('fee-moved'), changes: moved, currency: s.currency),
            const FormGap(),
          ],
          if (recordBesideList(context))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: lines),
                const SizedBox(width: AppSpacing.xl),
                Expanded(flex: 2, child: side),
              ],
            )
          else ...[
            lines,
            const FormGap.large(),
            side,
          ],
        ],
      ),
    );
  }

  /// What a person does with the proposed statement [s].
  Widget _acts(SessionFeeStatement s, {required bool? makesBill, required AsyncValue<List<PurchaseSummary>> bills}) {
    final l10n = context.l10n;
    final running = s.periodEnd.isAfter(ref.watch(businessDayProvider));
    final confirmed = [
      for (final x in widget.fees.statements)
        if (x.confirmed) ...x.lines.reversed.where((l) => l.kind == FeeLineKind.session),
    ];
    final teachers = {
      for (final l in [...s.lines, ...confirmed]) ?l.practitionerId: l.practitionerName ?? '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton(
              key: const ValueKey('fee-confirm'),
              // what confirming does is said first, so it waits until that is known
              onPressed: running || _busy || makesBill == null || bills.isLoading
                  ? null
                  : () => _confirm(
                      s,
                      makesBill: makesBill,
                      bills: switch (bills) {
                        AsyncData(:final value) => value,
                        _ => null,
                      },
                    ),
              child: Text(l10n.sessionFeeConfirm),
            ),
            OutlinedButton(
              key: const ValueKey('fee-update'),
              onPressed: _busy ? null : _propose,
              child: Text(l10n.sessionFeeUpdate),
            ),
            OutlinedButton(
              key: const ValueKey('fee-adjust'),
              onPressed: _busy
                  ? null
                  : () => showFeeAdjustmentSheet(
                      context,
                      currency: s.currency,
                      teachers: [for (final t in teachers.entries) (t.key, t.value)],
                      write: _write,
                      moved: () => _moved,
                    ),
              child: Text(l10n.sessionFeeAddAdjustment),
            ),
            if (confirmed.isNotEmpty)
              OutlinedButton(
                key: const ValueKey('fee-correct'),
                onPressed: _busy
                    ? null
                    : () => showFeeCorrectionSheet(
                        context,
                        currency: s.currency,
                        confirmed: confirmed,
                        write: _write,
                        moved: () => _moved,
                      ),
                child: Text(l10n.sessionFeeCorrect),
              ),
          ],
        ),
        if (running)
          Text(
            l10n.sessionFeeConfirmRunning(appFormatOf(context).calendarDay(s.periodEnd)),
            key: const ValueKey('fee-running'),
          ),
      ],
    );
  }
}
