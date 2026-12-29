// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from the page of a moved business to its new server: the page for a further server, filled in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/backend/backend_uri.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../workspace/domain/business_move.dart';
import '../../providers/business_people_providers.dart';

/// Opens the new server of [moved], once it has answered as the one the business went to.
class MovedGoThere extends ConsumerStatefulWidget {
  const MovedGoThere(this.moved, {super.key});

  final BusinessMoved moved;

  @override
  ConsumerState<MovedGoThere> createState() => _MovedGoThereState();
}

class _MovedGoThereState extends ConsumerState<MovedGoThere> {
  String? _problem;
  bool _asking = false;

  /// Asks the new server who it is, then opens the page on which the person changes to it.
  Future<void> _go() async {
    final l10n = context.l10n;
    final moved = widget.moved;
    setState(() => _asking = true);
    var isTrue = false;
    final problem = await guardSave(
      domain: 'instance',
      message: 'new server of a moved business not asked',
      action: () async {
        isTrue = await ref.read(newServerIsTrueProvider)(moved);
        if (isTrue) await ref.read(keepWayToNewServerProvider)(moved);
      },
      problem: (_) => l10n.businessMovedGoNoAnswer(moved.address),
    );
    if (!mounted) return;
    setState(() {
      _asking = false;
      _problem = problem ?? (isTrue ? null : l10n.businessMovedGoOther(moved.address));
    });
    if (_problem != null) return;
    unawaited(context.push(Routes.server, extra: BackendDescriptor(BackendEndpoint(moved.address, moved.key), label: moved.name)));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      FilledButton.icon(
        key: const ValueKey('business-moved-go'),
        onPressed: _asking ? null : _go,
        icon: const Icon(Icons.arrow_forward),
        label: Text(context.l10n.businessMovedGo),
      ),
      if (_problem case final problem?)
        InlineBanner(key: const ValueKey('business-moved-go-problem'), icon: Icons.error_outline, text: problem),
    ],
  );
}
