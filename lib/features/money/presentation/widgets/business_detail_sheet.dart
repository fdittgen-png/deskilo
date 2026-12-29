// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4167 -- the rows behind a figure of My businesses: the invoices of one
// business, one currency and (when a state was tapped) one state, or the
// obligations it has to pay in that currency, paged to completion with an
// explicit continuation. A refused read and a failed read each say so, with Try
// again for the failure: neither is an empty list. A row opens its business with
// the captured installation and workspace; the business's own screens decide who
// may act.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/operation_context.dart' show WorkspaceTarget;
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/business_payables.dart';
import '../../domain/business_receivables.dart';
import '../../domain/purchase_obligation.dart';
import '../../domain/supplier_payables_page.dart';
import '../../providers/business_receivables_providers.dart';
import '../my_finances_open.dart';

/// Which rows a tap on a figure asks for.
sealed class BusinessDetail {
  const BusinessDetail(this.target, this.name, this.currency);

  final WorkspaceTarget target;
  final String name;
  final String currency;
}

/// The invoices of a business, in one currency and optionally one state.
final class ReceivablesDetail extends BusinessDetail {
  const ReceivablesDetail(super.target, super.name, super.currency, this.state);

  final ReceivableState? state;
}

/// The obligations a business has to pay, in one currency and optionally to one
/// kind of creditor.
final class PayablesDetail extends BusinessDetail {
  const PayablesDetail(super.target, super.name, super.currency, this.creditorKind);

  final CreditorKind? creditorKind;
}

/// The figure [detail] stands behind, in the words it has on the page.
String _businessDetailWord(AppLocalizations l10n, BusinessDetail detail) => switch (detail) {
  ReceivablesDetail(:final state) => switch (state) {
    ReceivableState.toCollect => l10n.myBusinessToCollect,
    ReceivableState.declared => l10n.myBusinessDeclared,
    ReceivableState.receivedUnmatched => l10n.myBusinessReceived,
    ReceivableState.awaiting => l10n.myBusinessAwaiting,
    ReceivableState.refundDue => l10n.myBusinessRefunds,
    null => l10n.myBusinessStillOwed,
  },
  PayablesDetail(:final creditorKind) => switch (creditorKind) {
    CreditorKind.supplier => l10n.myBusinessSuppliers,
    CreditorKind.member => l10n.myBusinessMemberExpenses,
    null => l10n.cashHubToPay,
  },
};

/// Opens the rows behind a figure of My businesses.
Future<void> showBusinessDetail(
  BuildContext context,
  BusinessDetail detail,
) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => BusinessDetailSheet(detail: detail),
);

@visibleForTesting
class BusinessDetailSheet extends ConsumerWidget {
  const BusinessDetailSheet({super.key, required this.detail});

  final BusinessDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = personalFormatOf(context), money = format.moneyNamed(detail.currency);
    final filming = ref.watch(recordingPrivacyProvider);
    final hue = MeTokens.of(context).sourceHueOf(detail.target.workspaceId);
    MeEntry row(String id, String title, int cents, {required List<Widget> lines, required String? invoice}) => MeEntry(
      key: ValueKey('business-detail-row-$id'),
      title: title,
      hue: hue,
      corner: Text(money.formatMinor(cents), key: ValueKey('business-detail-amount-$id')),
      lines: lines,
      onTap: () {
        Navigator.of(context).pop();
        unawaited(openMyInvoice(context, ref, detail.target, invoice, detail.name));
      },
    );
    return MeSheet(
      title: detail.name,
      about: Text('${_businessDetailWord(l10n, detail)} · ${detail.currency}'),
      fills: true,
      // the rows already read are the ones of before: when recording is switched they are read again
      child: KeyedSubtree(
        key: ValueKey(filming),
        child: switch (detail) {
          final ReceivablesDetail d => _PagedRows<ReceivableInvoiceRow, ReceivablesCursor>(
            key: ValueKey('business-detail-${d.target.financeKey}-${d.currency}-${d.state?.wire}'),
            load: (after) async {
              final page = await ref.read(businessDetailLoaderProvider).receivables(
                d.target.workspaceId,
                d.currency,
                state: d.state,
                after: after,
              );
              return (rows: page.rows, next: page.next);
            },
            isRefusal: (e) => e is BusinessReceivablesRefusal,
            rowBuilder: (r) => row(
              r.invoiceId,
              r.number,
              r.stillDueCents + r.awaitingCents,
              invoice: r.invoiceId,
              lines: [
                Text(r.memberName),
                Text(l10n.myBusinessIssued(format.dates(DateShape.date).format(format.wall(r.issuedAt)))),
                if (r.refundWaitingCents != 0) Text('${l10n.myBusinessRefundWaits} · ${money.formatMinor(r.refundWaitingCents)}'),
              ],
            ),
          ),
          final PayablesDetail d => _PagedRows<PayableRow, SupplierPayablesCursor>(
            key: ValueKey('business-detail-${d.target.financeKey}-${d.currency}-${d.creditorKind?.wire}'),
            load: (after) async {
              final page = await ref.read(businessDetailLoaderProvider).payables(
                d.target.workspaceId,
                d.currency,
                creditorKind: d.creditorKind?.wire,
                after: after,
              );
              return (rows: page.rows, next: page.next);
            },
            isRefusal: (e) => e is BusinessPayablesRefusal,
            rowBuilder: (r) => row(
              r.obligation.id,
              r.obligation.creditorName ?? l10n.myBusinessMemberExpenses,
              r.obligation.remainingCents,
              invoice: null,
              lines: [if (r.purchase.reference.isNotEmpty) Text(r.purchase.reference)],
            ),
          ),
        },
      ),
    );
  }
}

typedef _Page<R, C> = ({List<R> rows, C? next});

/// Rows loaded page by page: the continuation is the server's, a refusal and a
/// failure are each said, and nothing is dropped between pages.
class _PagedRows<R, C> extends StatefulWidget {
  const _PagedRows({
    super.key,
    required this.load,
    required this.isRefusal,
    required this.rowBuilder,
  });

  final Future<_Page<R, C>> Function(C? after) load;
  final bool Function(Object error) isRefusal;
  final Widget Function(R row) rowBuilder;

  @override
  State<_PagedRows<R, C>> createState() => _PagedRowsState<R, C>();
}

class _PagedRowsState<R, C> extends State<_PagedRows<R, C>> {
  final _rows = <R>[];
  C? _next;
  bool _started = false;
  bool _loading = false;
  bool _refused = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_more());
  }

  Future<void> _more() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.load(_next);
      if (!mounted) return;
      setState(() {
        _rows.addAll(page.rows);
        _next = page.next;
        _started = true;
      });
    } on Object catch (e, st) {
      if (!mounted) return;
      if (widget.isRefusal(e)) {
        setState(() => _refused = true);
      } else {
        TraceLogger.instance.warn(
          'money',
          'a page of the rows behind a figure of My businesses could not be read',
          error: e,
          stackTrace: st,
        );
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_refused) {
      return MeNothing(
        key: const ValueKey('business-detail-refused'),
        icon: Icons.lock_outline_rounded,
        text: l10n.myBusinessDetailRefused,
      );
    }
    return ListView(
      key: const ValueKey('business-detail-rows'),
      padding: const EdgeInsets.only(bottom: MeSpace.s6),
      children: [
        for (final r in _rows) widget.rowBuilder(r),
        if (_started && _rows.isEmpty) MeNothing(icon: Icons.inbox_outlined, text: l10n.myBusinessDetailEmpty),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(MeSpace.s4),
            child: LimitedBox(maxHeight: 64, child: LoadingView()),
          ),
        if (_failed)
          MeNotice(
            key: const ValueKey('business-detail-failed'),
            text: l10n.myBusinessUnavailable,
            action: l10n.myBusinessRetry,
            actionKey: const ValueKey('business-detail-retry'),
            onAction: _more,
          ),
        if (!_loading && !_failed && _started && _next != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
              child: TextButton(
                key: const ValueKey('business-detail-more'),
                onPressed: _more,
                child: Text(l10n.portalDirectoryShowMore),
              ),
            ),
          ),
      ],
    );
  }
}
