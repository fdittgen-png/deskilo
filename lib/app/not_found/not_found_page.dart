// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4695 -- an unknown address says so: the address asked for, and the way back to where the app opens. At the desk the
// menu stays beside it.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart' show kHomeAddress;
import '../../core/theme/app_spacing.dart';
import '../../core/ui/kit/page_bar.dart';

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key, required this.address});

  /// The address that was asked for, shown as it was typed or followed.
  final String address;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: pageBar(context, title: l10n.notFoundTitle),
      body: Center(
        child: SingleChildScrollView(
          padding: AppSpacing.lgAll,
          child: Column(
            key: const ValueKey('not-found'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.travel_explore_outlined,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.notFoundBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              if (address.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                SelectableText(
                  address,
                  key: const ValueKey('not-found-address'),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                key: const ValueKey('not-found-home'),
                onPressed: () => context.go(kHomeAddress),
                child: Text(l10n.notFoundHome),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
