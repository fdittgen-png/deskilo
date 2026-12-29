// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tells somebody whose membership a business ended after a move that it did, in one sentence that blames nobody.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../providers/ended_access_provider.dart';

/// One line for each business that ended a membership of the reader; nothing at all otherwise.
class EndedAccess extends ConsumerWidget {
  const EndedAccess({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(endedAccessProvider).value ?? const <String>[]; // empty-ok: a notice that is not read yet holds up no page
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, name) in names.indexed)
          InlineBanner(key: ValueKey('ended-access-$i'), icon: Icons.info_outline, text: context.l10n.moveAccessEnded(name)),
      ],
    );
  }
}
