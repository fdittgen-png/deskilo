// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';

/// The supplier a bill is from, or none. As wide as its section: a long name is cut, not the field.
class PurchaseBillSupplierField extends StatelessWidget {
  const PurchaseBillSupplierField({
    required this.suppliers,
    required this.supplierId,
    required this.onChanged,
    super.key,
  });

  final List<Supplier> suppliers;
  final String? supplierId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDropdownField<String?>(
      key: const ValueKey('purchase-supplier'),
      // while the suppliers are read, the one chosen is no choice of the list yet; the form keeps it
      value: suppliers.any((s) => s.id == supplierId) ? supplierId : null,
      label: l10n.purchaseBillOptional(l10n.purchasesSupplier),
      items: [
        (null, l10n.purchasesNoSupplier),
        // the number only tells two suppliers of one name apart
        for (final s in suppliers)
          (s.id, suppliers.where((o) => o.name == s.name).length > 1 ? '${s.number} · ${s.name}' : s.name),
      ],
      onChanged: onChanged,
    );
  }
}
