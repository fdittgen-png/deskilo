// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The servers that refused a status message or a membership for good, for the operator of this one: which, since when, what to do, the button
// that sends the same message again and the one that records it as settled in another way, and what was settled last.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/stopped_outside.dart';
import '../../../workspace/presentation/widgets/attention_stopped_words.dart';
import '../../../workspace/providers/stopped_outside_providers.dart';
import 'second_factor_sheet.dart';
import 'settle_statuses_form.dart';

/// The list of them and of the settled ones, in the section of the other servers; nothing while there are none.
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

  /// Asks for the second factor, then with whom and how the messages of [server] were settled, and says what came of it.
  Future<void> _settle(RefusedStatuses server) async {
    if (!await SecondFactorSheet.ask(context, ref) || !mounted) return;
    int? settled;
    await showTask<bool>(
      context,
      size: TaskSize.short,
      builder: (_) => SettleStatusesForm(server: server, onSettled: (count) => settled = count),
    );
    if (!mounted || settled == null) return;
    AppSnack.info(context, settled == 0 ? context.l10n.settledStatusesBefore : context.l10n.settledStatusesDone);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AsyncReadBody<List<RefusedStatuses>>.part(
        value: ref.watch(refusedStatusesProvider),
        onRetry: () => ref.invalidate(refusedStatusesProvider),
        data: (servers) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final server in servers) ..._refused(context, server)],
        ),
      ),
      const _SettledStatusesList(),
    ],
  );

  /// The line of [server] and what the operator can do about it.
  List<Widget> _refused(BuildContext context, RefusedStatuses server) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return [
      ListTile(
        key: ValueKey('refused-statuses-${server.id}'),
        contentPadding: EdgeInsets.zero,
        title: Text(refusedStatusTitle(l10n, server)),
        subtitle: switch (server.since) {
          final since? => Text(l10n.attentionWaitingSince(format.dates(DateShape.date).format(format.wall(since)))),
          null => null,
        },
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (server.again)
              OutlinedButton(
                key: ValueKey('refused-statuses-again-${server.id}'),
                onPressed: _sending == null ? () => _again(server) : null,
                child: Text(l10n.refusedStatusesAgain),
              ),
            OutlinedButton(
              key: ValueKey('refused-statuses-settle-${server.id}'),
              onPressed: _sending == null ? () => _settle(server) : null,
              child: Text(l10n.settledStatusesSettle),
            ),
          ],
        ),
      ),
    ];
  }
}

/// Which server and how many, in the words of its kind.
String _settledTitle(AppLocalizations l10n, SettledStatuses one) => switch (one.kind) {
  ServerMessageKind.status || null => l10n.settledStatusesLine(one.server, one.count),
  ServerMessageKind.membership => l10n.settledMembershipsLine(one.server, one.count),
  ServerMessageKind.endedMembership => l10n.settledEndedMembershipsLine(one.server, one.count),
};

/// What was settled last with other servers: which server, how many messages, the note, when and by whom. Nothing while none was.
class _SettledStatusesList extends ConsumerWidget {
  const _SettledStatusesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AsyncReadBody<List<SettledStatuses>>.part(
      value: ref.watch(settledStatusesProvider),
      onRetry: () => ref.invalidate(settledStatusesProvider),
      data: (settled) => Column(
        key: const ValueKey('settled-statuses'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (settled.isNotEmpty) Text(l10n.settledStatusesTitle, style: Theme.of(context).textTheme.titleSmall),
          for (final one in settled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_settledTitle(l10n, one)),
              subtitle: Text(
                [
                  one.note,
                  [if (one.at case final at?) format.dates(DateShape.date).format(format.wall(at)), ?one.who].join(' · '),
                ].join('\n'),
              ),
            ),
        ],
      ),
    );
  }
}
