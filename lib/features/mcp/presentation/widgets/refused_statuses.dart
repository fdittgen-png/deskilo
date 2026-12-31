// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The joined servers that refused a status message for good, for the operator of this one: which, since when, what to do, and the
// button that sends the same message again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../workspace/domain/stopped_outside.dart';
import '../../../workspace/providers/stopped_outside_providers.dart';
import 'second_factor_sheet.dart';

/// The list of them, in the section of the other servers; nothing while none refused.
class RefusedStatusesPart extends ConsumerStatefulWidget {
  const RefusedStatusesPart({super.key});

  @override
  ConsumerState<RefusedStatusesPart> createState() => _RefusedStatusesPartState();
}

class _RefusedStatusesPartState extends ConsumerState<RefusedStatusesPart> {
  /// The server whose messages are being sent again; its button waits, so that a second tap sends nothing.
  String? _sending;

  /// Asks for the second factor, sends the messages for [server] again as they are, and says what came of it.
  Future<void> _again(RefusedStatuses server) async {
    if (_sending != null) return;
    setState(() => _sending = server.id);
    try {
      if (!await SecondFactorSheet.ask(context, ref) || !mounted) return;
      StatusesAgain? said;
      final l10n = context.l10n;
      final problem = await guardSave(
        domain: 'instance',
        message: 'status messages not sent again',
        action: () async => said = await ref.read(sendStatusesAgainProvider)(server.id),
        problem: (error) => knownRefusalText(l10n, error) ?? l10n.refusedStatusesNotSent,
      );
      if (!mounted) return;
      if (problem != null) return AppSnack.error(context, problem);
      AppSnack.info(context, (said?.again ?? 0) > 0 ? l10n.refusedStatusesSent(server.server) : l10n.refusedStatusesLate);
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AsyncReadBody<List<RefusedStatuses>>.part(
      value: ref.watch(refusedStatusesProvider),
      onRetry: () => ref.invalidate(refusedStatusesProvider),
      data: (servers) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final server in servers)
            ListTile(
              key: ValueKey('refused-statuses-${server.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.attentionRefusedStatus(server.server, server.count)),
              subtitle: Text(
                [
                  if (server.since case final since?)
                    l10n.attentionWaitingSince(format.dates(DateShape.date).format(format.wall(since))),
                  if (!server.again) l10n.refusedStatusesLate,
                ].join(' · '),
              ),
            ),
          for (final server in servers)
            if (server.again)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    key: ValueKey('refused-statuses-again-${server.id}'),
                    onPressed: _sending == null ? () => _again(server) : null,
                    child: Text(l10n.refusedStatusesAgain),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
