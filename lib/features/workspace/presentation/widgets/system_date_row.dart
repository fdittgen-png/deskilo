// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from the settings of a test business to the page of its date.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../domain/workspace.dart';
import '../../providers/workspace_clock_providers.dart';

/// Opens the page of the date, for whom that page is open (systemDateOfferedProvider).
class SystemDateRow extends ConsumerWidget {
  const SystemDateRow(this.workspace, {super.key});

  final Workspace workspace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!workspace.isDevelopment || !ref.watch(systemDateOfferedProvider(workspace.id))) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('system-date-row'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.edit_calendar_outlined),
      title: Text(l10n.systemDatePageTitle),
      subtitle: Text(l10n.systemDateRowHint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(context.push(Routes.systemDate)),
    );
  }
}
