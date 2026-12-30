// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tells somebody whose membership a business ended after a move that it did, in one sentence that blames nobody; and where the business
// is that they opened last, once its old records are gone here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../providers/ended_access_provider.dart';

/// One line for each business that ended a membership of the reader, and one for the business that is not here any more; nothing at all
/// otherwise.
class EndedAccess extends ConsumerWidget {
  const EndedAccess({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(endedAccessProvider).value ?? const <String>[]; // empty-ok: a notice that is not read yet holds up no page
    // not while it is read again: the last answer can be another account's
    final gone = switch (ref.watch(movedGoneProvider)) {
      AsyncData(:final value, isLoading: false) => value,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, name) in names.indexed)
          InlineBanner(key: ValueKey('ended-access-$i'), icon: Icons.info_outline, text: context.l10n.moveAccessEnded(name)),
        if (gone != null)
          InlineBanner(
            key: const ValueKey('moved-gone'),
            icon: Icons.info_outline,
            severity: InlineBannerSeverity.info,
            text: context.l10n.movedGoneNotice(gone.business),
            actionLabel: context.l10n.movedGoneShow,
            actionKey: const ValueKey('moved-gone-show'),
            onAction: () => unawaited(context.push(Routes.businessMovedOf(gone.id, server: gone.server))),
          ),
      ],
    );
  }
}
