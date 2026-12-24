// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "employees": which role holds a right over pay, and then the employment of each person. Both are set on
// their own pages; the step says in which order and opens them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';

/// The way to the rights over pay and to the employees.
class SetupEmployeesStep extends ConsumerWidget {
  const SetupEmployeesStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final readsPay = held.contains(WorkspacePermission.viewPay) || held.contains(WorkspacePermission.managePay);
    return ListView(
      key: const ValueKey('setup-employees'),
      padding: AppSpacing.lgAll,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(l10n.setupStepHint('employees'))),
            HelpDot(l10n.featureEmployeesTitle, anchor: HelpAnchor.employment),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (held.contains(WorkspacePermission.manageRoles))
          _Way(
            id: 'setup-employees-roles',
            icon: Icons.admin_panel_settings_outlined,
            label: l10n.setupEmployeesRoles,
            route: '/roles',
          ),
        if (readsPay)
          _Way(
            id: 'setup-employees-open',
            icon: Icons.work_outline,
            label: l10n.setupEmployeesOpen,
            route: Routes.membersEmployees,
          )
        else
          Text(l10n.setupEmployeesNoRight, key: const ValueKey('setup-employees-no-right')),
      ],
    );
  }
}

/// One page the step leads to.
class _Way extends StatelessWidget {
  const _Way({required this.id, required this.icon, required this.label, required this.route});

  final String id;
  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: OutlinedButton.icon(
      key: ValueKey(id),
      icon: Icon(icon),
      label: Text(label),
      onPressed: () => unawaited(context.push(route)),
    ),
  );
}
