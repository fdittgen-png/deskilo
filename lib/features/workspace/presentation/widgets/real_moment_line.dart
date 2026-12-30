// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A record of a business with a chosen date shows the date of the business. This line beside it says when it was really made.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/workspace_clock.dart';
import '../../providers/workspace_clock_providers.dart';
import '../clock_words.dart';

/// "Really made on ..." for the record with this [id] of the business [workspaceId]. Nothing, and no question to the server, where
/// the business never had a chosen date.
class RealMomentLine extends ConsumerWidget {
  const RealMomentLine.invoice({required this.workspaceId, required this.id, super.key}) : _record = MadeRecord.invoice;
  const RealMomentLine.order({required this.workspaceId, required this.id, super.key}) : _record = MadeRecord.order;
  const RealMomentLine.onlinePayment({required this.workspaceId, required this.id, super.key}) : _record = MadeRecord.onlinePayment;
  const RealMomentLine.booking({required this.workspaceId, required this.id, super.key}) : _record = MadeRecord.booking;

  final MadeRecord _record;
  final String workspaceId, id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(businessHadDateProvider)) return const SizedBox.shrink();
    final made = madeAtProvider((business: workspaceId, record: _record, id: id));
    final clock = ref.watch(workspaceClockProvider(workspaceId)).settled?.clock, format = ref.watch(appFormatProvider);
    return AsyncReadBody<DateTime?>.part(
      value: ref.watch(made),
      onRetry: () => ref.invalidate(made),
      data: (at) => at == null || clock == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Text(
                context.l10n.systemDateReallyMade(clockMoment(format, clock, at)),
                key: const ValueKey('really-made'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
    );
  }
}
