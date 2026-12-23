// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4952 -- the examples of the Demo, beside its plain start: each names the
// job, the person and their role, and starts the Demo there.
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../demo_examples.dart';
import '../demo_link.dart';
import '../demo_recovery.dart';

/// The examples, one row each; [onPick] receives the chosen example's link.
class DemoExamplesList extends StatelessWidget {
  const DemoExamplesList({super.key, required this.onPick});

  final ValueChanged<DemoLink> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.demoExamplesTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final e in DemoExample.values)
          ListTile(
            key: ValueKey('demo-example-${e.name}'),
            contentPadding: EdgeInsets.zero,
            title: Text(_job(l10n, e)),
            subtitle: Text(_who(l10n, e)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onPick(e.link),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.rule_outlined),
          title: Text(l10n.overviewNeedsAttention),
          children: [
            for (final item in demoRecoveryCases(l10n))
              ListTile(
                key: ValueKey('demo-recovery-${item.link.workspaceId}-${item.link.to}-${item.link.record}'),
                title: Text(item.task),
                subtitle: Text(item.context),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onPick(item.link),
              ),
          ],
        ),
      ],
    );
  }
}

String _job(AppLocalizations l10n, DemoExample e) => switch (e) {
  DemoExample.coworking => l10n.demoExampleCoworking,
  DemoExample.shop => l10n.demoExampleShop,
  DemoExample.studio => l10n.demoExampleStudio,
  DemoExample.pilates => l10n.demoExamplePilates,
  DemoExample.practice => l10n.demoExamplePractice,
  DemoExample.consultancy => l10n.demoExampleConsultancy,
  DemoExample.personal => l10n.demoExamplePersonal,
};

String _who(AppLocalizations l10n, DemoExample e) => switch (e) {
  DemoExample.coworking => l10n.demoExampleCoworkingWho,
  DemoExample.shop => l10n.demoExampleShopWho,
  DemoExample.studio => l10n.demoExampleStudioWho,
  DemoExample.pilates => l10n.demoExamplePilatesWho,
  DemoExample.practice => l10n.demoExamplePracticeWho,
  DemoExample.consultancy => l10n.demoExampleConsultancyWho,
  DemoExample.personal => l10n.demoExamplePersonalWho,
};
