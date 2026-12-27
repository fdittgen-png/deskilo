// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer of a counter sale: one of the business's members, found by name. The sheet answers the member
// chosen, `(null,)` for a sale to nobody named, or null when it was closed without a choice.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/collation.dart' show foldForSearch;
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/counter_till.dart' show TillCustomer;
import 'was_member_text.dart';

/// Asks the sale's customer among those of [customers] a sale can name, [current] marked.
Future<(TillCustomer?,)?> pickTillCustomer(
  BuildContext context, {
  required List<TillCustomer> customers,
  TillCustomer? current,
}) => showAppSheet<(TillCustomer?,)>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _CustomerSheet(customers: customers, current: current),
);

class _CustomerSheet extends StatefulWidget {
  const _CustomerSheet({required this.customers, required this.current});

  final List<TillCustomer> customers;
  final TillCustomer? current;

  @override
  State<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends State<_CustomerSheet> {
  final _search = TextEditingController();
  String _needle = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = [
      for (final c in widget.customers)
        if (c.offered && (_needle.isEmpty || foldForSearch(c.name).contains(_needle))) c,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(l10n.invoicingColCustomer)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AppTextField(
              key: const ValueKey('till-customer-search'),
              controller: _search,
              label: l10n.tillCustomerSearch,
              autofocus: true,
              onChanged: (text) =>
                  setState(() => _needle = foldForSearch(text.trim())),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  key: const ValueKey('till-customer-none'),
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text(l10n.tillCustomerNone),
                  selected: widget.current == null,
                  onTap: () => Navigator.of(context).pop((null,)),
                ),
                for (final c in shown)
                  ListTile(
                    key: ValueKey('till-customer-${c.id}'),
                    leading: const Icon(Icons.person_outline),
                    title: Text(c.name),
                    subtitle: switch (wasMemberText(context, c.wasMember)) {
                      final was? => Text(was),
                      null => null,
                    },
                    selected: widget.current?.id == c.id,
                    onTap: () => Navigator.of(context).pop((c,)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
