// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Proof of transport" on the page of an invoice for goods without VAT: for each country what is missing and until when, and the
// papers recorded, the withdrawn ones with their reason. Nothing here changes the invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/goods_proof.dart';
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import '../../providers/goods_proof_providers.dart';
import '../screens/money_view_data.dart' show MoneyViewData;
import 'goods_proof_sheets.dart';
import 'goods_proof_words.dart';

/// The proofs of [invoice]; nothing for one without such goods, and for its customer, who never sees them.
class GoodsProofsCard extends ConsumerWidget {
  const GoodsProofsCard({super.key, required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final free = invoice.lines.any((l) => l.goodsFreeOfVat != null);
    if (!free || !MoneyViewData.mayReadCustomerMoney(ref)) return const SizedBox.shrink();
    final key = (workspaceId: invoice.workspaceId, invoiceId: invoice.id);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('goods-proofs'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Row(children: [
              Expanded(child: KitLabel(context.l10n.goodsProofTitle)),
              HelpDot(context.l10n.goodsProofTitle, anchor: MoneyHelpAnchor.moneyGoodsProofs),
            ]),
            AsyncReadBody<InvoiceGoodsProofs>.part(
              value: ref.watch(invoiceGoodsProofsProvider(key)),
              retryKey: const ValueKey('goods-proofs-retry'),
              onRetry: () => ref.invalidate(invoiceGoodsProofsProvider(key)),
              data: (proofs) => _Proofs(invoice: key, proofs: proofs),
            ),
          ],
        ),
      ),
    );
  }
}

/// The [proofs] of the [invoice], once they are read.
class _Proofs extends ConsumerWidget {
  const _Proofs({required this.invoice, required this.proofs});

  final InvoiceKey invoice;
  final InvoiceGoodsProofs proofs;

  /// Whether buttons stand here: for whoever may record, on an invoice that still asks for papers.
  bool get _open => proofs.may && proofs.asks;

  /// The heading of the country [to].
  Widget _heading(BuildContext context, String to) => Text(
    context.l10n.goodsProofWay(localizedCountryName(context.l10n, to)),
    style: Theme.of(context).textTheme.titleSmall,
  );

  /// What the papers of [way] lack and by when, or that nothing lacks.
  List<Widget> _state(BuildContext context, GoodsProofWay way) {
    final l10n = context.l10n;
    if (way.missing.isEmpty) return [Text(l10n.goodsProofComplete, key: ValueKey('goods-proof-complete-${way.to}'))];
    return [
      for (final gap in way.missing)
        Text(goodsProofGapText(l10n, gap), key: ValueKey('goods-proof-missing-${way.to}-${gap?.wire ?? 'unknown'}')),
      ?switch (goodsProofDayText(context, way.day, due: way.due)) {
        final day? => Text(day, key: ValueKey('goods-proof-day-${way.to}')),
        null => null,
      },
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final countries = {for (final w in proofs.ways) w.to};
    // a paper for a country the invoice does not name here still stays readable
    final others = [for (final r in proofs.records) if (!countries.contains(r.to)) r];
    final askable = [for (final w in proofs.ways) if (w.kinds.isNotEmpty) w];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        if (!proofs.asks) Text(l10n.goodsProofClosed, key: const ValueKey('goods-proof-closed')),
        for (final way in proofs.ways) ...[
          _heading(context, way.to),
          if (proofs.asks) ..._state(context, way),
          for (final r in proofs.records)
            if (r.to == way.to) _Paper(invoice: invoice, paper: r, mayWithdraw: _open && !r.withdrawn),
        ],
        for (final r in others) _Paper(invoice: invoice, paper: r, mayWithdraw: _open && !r.withdrawn),
        if (_open && askable.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('goods-proof-add'),
              onPressed: () => showGoodsProofSheet(
                context,
                invoice,
                askable,
                today: ref.read(invoicingBusinessProvider).dayOf(ref.read(clockProvider).now()),
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.goodsProofAdd),
            ),
          ),
      ],
    );
  }
}

/// One recorded [paper]: what it is, who issued it, its number and day, and who recorded it. A withdrawn one is struck through and
/// says why.
class _Paper extends StatelessWidget {
  const _Paper({required this.invoice, required this.paper, required this.mayWithdraw});

  final InvoiceKey invoice;
  final GoodsProofRecord paper;
  final bool mayWithdraw;

  /// Who recorded the paper and when, by name where it is known.
  String _recorded(BuildContext context, String Function(DateTime?) said) => paper.by.isEmpty
      ? context.l10n.goodsProofRecordedOn(said(paper.on))
      : context.l10n.goodsProofRecordedBy(paper.by, said(paper.on));

  /// Who took the paper back, when and why.
  String _withdrawn(BuildContext context, String Function(DateTime?) said) => paper.withdrawnBy.isEmpty
      ? context.l10n.goodsProofWithdrawnOn(said(paper.withdrawnOn), paper.withdrawnReason)
      : context.l10n.goodsProofWithdrawnBy(paper.withdrawnBy, said(paper.withdrawnOn), paper.withdrawnReason);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = appFormatOf(context).dates(DateShape.date);
    String said(DateTime? day) => day == null ? '' : dates.format(day);
    final struck = paper.withdrawn ? const TextStyle(decoration: TextDecoration.lineThrough) : null;
    return Column(
      key: ValueKey('goods-proof-${paper.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(goodsProofKindLabel(l10n, paper.kind), style: struck),
        Text(
          [
            paper.issuer,
            if (paper.reference.isNotEmpty) paper.reference,
            if (paper.paperOn case final day?) said(day),
          ].join(' · '),
          style: struck,
        ),
        if (paper.note.isNotEmpty) Text(paper.note),
        Text(_recorded(context, said), style: Theme.of(context).textTheme.bodySmall),
        if (paper.withdrawn) Text(_withdrawn(context, said)),
        if (mayWithdraw)
          TextButton(
            key: ValueKey('goods-proof-withdraw-${paper.id}'),
            onPressed: () => showGoodsProofWithdrawal(context, invoice.workspaceId, paper.id),
            child: Text(l10n.goodsProofWithdraw),
          ),
      ],
    );
  }
}
