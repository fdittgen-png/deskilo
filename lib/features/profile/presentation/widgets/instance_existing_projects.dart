// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/instance/management_api.dart';
import '../../../../core/ui/kit/kit_card.dart';

/// #1308 — the account's existing projects as a short pick list in the kit's card (#4795): one row per project,
/// its region and its state under its name; a tap resumes the wizard on that project.
class InstanceExistingProjects extends StatelessWidget {
  const InstanceExistingProjects({
    super.key,
    required this.projects,
    required this.onPick,
  });

  final List<SupabaseProject> projects;

  /// Null while a step runs: nothing can be picked then.
  final ValueChanged<SupabaseProject>? onPick;

  @override
  Widget build(BuildContext context) => KitCard(
    padding: EdgeInsets.zero,
    // The rows paint their ink on their own material, inside the card's surface.
    child: Material(
      type: MaterialType.transparency,
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in projects)
          ListTile(
            key: ValueKey('instance-existing-${p.ref}'),
            leading: const Icon(Icons.dns_outlined),
            title: Text(p.name),
            subtitle: Text([p.region, p.status].join(' · ')),
            onTap: onPick == null ? null : () => onPick!(p),
          ),
        ],
      ),
    ),
  );
}
