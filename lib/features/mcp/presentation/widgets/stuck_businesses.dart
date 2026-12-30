// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the Diagnostics page's tab of the jobs: the test businesses whose chosen date is stuck on a day. Each says the day and the job, no
// record of the business, and leads to its page of the date, where the operator tries the day again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../workspace/domain/workspace_clock.dart';
import '../../../workspace/presentation/clock_words.dart';
import '../../../workspace/providers/instance_providers.dart';

/// The businesses whose day is stuck; nothing while there is none, or on a server that does not say it.
class StuckBusinesses extends ConsumerWidget {
  const StuckBusinesses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<StuckBusiness>?>.part(
    value: ref.watch(stuckBusinessesProvider),
    onRetry: () => ref.invalidate(stuckBusinessesProvider),
    data: (stuck) => stuck == null || stuck.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeading(context.l10n.systemDateStuck),
              for (final one in stuck) _Row(one),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
  );
}

/// One business with its day, its job and the code for support; pressed, its page of the date.
class _Row extends ConsumerWidget {
  const _Row(this.one);

  final StuckBusiness one;

  /// Opens the page of the date and reads the list again afterwards: the day may have gone through.
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await context.push('${Routes.systemDate}/${one.id}');
    if (context.mounted) ref.invalidate(stuckBusinessesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, at = one.stopped, codes = stoppedDayCodes(at);
    return ListTile(
      key: ValueKey('stuck-business-${one.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.event_busy_outlined, color: Theme.of(context).colorScheme.error),
      title: Text(one.name),
      subtitle: Text(
        ['${clockDay(ref.watch(appFormatProvider), at.day)} · ${clockJobName(l10n, at.job)}', if (codes != null) l10n.systemDateCode(codes)].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(context, ref),
    );
  }
}
