// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One business the person has left, among their own data: what it still keeps and until when, and the erasure.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/rights_request.dart';
import '../../providers/profile_providers.dart';
import 'erasure_preview_view.dart';
import 'privacy_erase_tile.dart';

/// What [business] keeps of whoever has left it, as its server answers, and the way to have it erased.
class LeftBusinessData extends ConsumerWidget {
  const LeftBusinessData({super.key, required this.business});

  final LeftBusiness business;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LeftBusiness(:id, :name, :test) = business;
    return Column(
      key: ValueKey('privacy-left-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                test ? '$name · ${context.l10n.profilesPairDev}' : name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              AsyncReadBody.part(
                value: ref.watch(myErasureInProvider(id)),
                onRetry: () => ref.invalidate(myErasureInProvider(id)),
                data: (preview) => ErasurePreviewView(preview: preview),
              ),
            ],
          ),
        ),
        PrivacyEraseTile(id: id, name: name, left: true),
      ],
    );
  }
}
