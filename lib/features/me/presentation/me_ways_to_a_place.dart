// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import 'me_shell.dart';

/// The ways to a first place: join one or look for one, then open one's own.
class MeWaysToAPlace extends StatelessWidget {
  const MeWaysToAPlace({super.key, required this.keys, required this.onCreate});

  /// What the keys of its buttons begin with: `<keys>-join`, `<keys>-discover`, `<keys>-create`.
  final String keys;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: MeSpace.s2,
      runSpacing: MeSpace.s2,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          key: ValueKey('$keys-join'),
          icon: const Icon(Icons.qr_code_2_outlined),
          label: Text(l10n.meJoinSpace),
          onPressed: () => context.push(Routes.onboardingJoin),
        ),
        OutlinedButton.icon(
          key: ValueKey('$keys-discover'),
          icon: const Icon(Icons.travel_explore_outlined),
          label: Text(l10n.mySpacesDiscover),
          onPressed: () => context.go(MeTab.discover.path),
        ),
        TextButton.icon(
          key: ValueKey('$keys-create'),
          icon: const Icon(Icons.add_business_outlined),
          label: Text(l10n.meCreateSpace),
          onPressed: onCreate,
        ),
      ],
    );
  }
}
