// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/carnets.dart';
import '../../providers/credit_providers.dart';
import 'carnet_sale_sheet.dart';

/// #1279 — on a member's page: how many carnet half-days they can still
/// spend, and — for whoever issues invoices — selling them another.
class MemberCarnetTile extends ConsumerWidget {
  const MemberCarnetTile({
    super.key,
    required this.memberId,
    required this.canSell,
  });

  final String memberId;
  final bool canSell;

  /// Asks which carnet, with its amount on the button, then sells it.
  Future<void> _sell(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final currency = ref.read(spaceCurrencyProvider);
    if (currency == null) return;
    final productId = await showCarnetSale(
      context,
      currency: currency,
      chargesVat: ref.read(businessChargesVatProvider),
    );
    if (productId == null || !context.mounted) return;
    if (await runGuarded(
      context,
      domain: 'money',
      message: 'carnet sale failed',
      action: () => sellCarnet(ref, memberId, productId),
    )) {
      if (context.mounted) {
        AppSnack.success(context,
            l10n.carnetSold);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final balance = ref.watch(memberCreditBalanceProvider(memberId)).value;
    return ListTile(
      key: const ValueKey('member-carnets'),
      leading: const Icon(Icons.confirmation_number_outlined),
      title: Text(l10n.carnetsTitle),
      subtitle: balance == null
          ? null
          : Text(l10n.carnetBalance(balance)),
      trailing: canSell ? const Icon(Icons.add_shopping_cart) : null,
      onTap: canSell ? () => _sell(context, ref) : null,
    );
  }
}
