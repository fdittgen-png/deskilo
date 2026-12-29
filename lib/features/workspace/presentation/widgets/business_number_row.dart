// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The number by which the operator of the server finds a business, in the settings of that business, to be copied.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/copy_value.dart';

/// The number of the business [id] with a button that copies it.
class BusinessNumberRow extends StatelessWidget {
  const BusinessNumberRow({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('business-number'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.tag),
      title: Text(l10n.businessRestNumber),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(id), Text(l10n.businessRestNumberHint)],
      ),
      trailing: CopyValueButton(key: const ValueKey('business-number-copy'), value: id),
    );
  }
}
