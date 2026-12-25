// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_radius.dart';
import '../../core/ui/kit/kit_card.dart';

/// The way from the Master data page to the page that brings records from a file.
class MasterDataTakeOnRow extends StatelessWidget {
  /// The row, for whoever may bring at least one kind.
  const MasterDataTakeOnRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return KitCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          key: const ValueKey('master-data-take-on'),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
          leading: Icon(Icons.upload_file_outlined, color: Theme.of(context).colorScheme.primary),
          title: Text(l10n.featureDataTakeOnTitle),
          subtitle: Text(l10n.takeOnRowNote),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.takeOn),
        ),
      ),
    );
  }
}
