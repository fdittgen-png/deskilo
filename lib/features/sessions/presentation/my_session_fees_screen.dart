// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a freelance teacher earned, month by month: their own confirmed statements, opened from the calendar in Me where they
// read their own sessions. The server answers the lines about the reader alone, so nothing of the studio or of another
// teacher can stand here; how the fees are billed is the studio's and is not shown.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../providers/session_fee_providers.dart';
import 'session_fee_statement_lines.dart';

/// The reader's own fee statements, the latest month first.
class MySessionFeesScreen extends ConsumerWidget {
  const MySessionFeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).settled?.id;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.mySessionFeesTitle,
        actions: [HelpDot(l10n.mySessionFeesTitle, anchor: HelpAnchor.mySessionFees)],
      ),
      body: workspaceId == null
          ? const SizedBox.shrink()
          : AsyncReadBody(
              value: ref
                  .watch(myFeeStatementsProvider(workspaceId))
                  .shownRead(keep: ref.watch(keepsShownPeopleProvider)),
              onRetry: () => ref.invalidate(myFeeStatementsProvider(workspaceId)),
              retryKey: const ValueKey('my-fees-retry'),
              data: (statements) => SingleChildScrollView(
                padding: AppSpacing.gutterAll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      statements.isEmpty ? l10n.mySessionFeesNone : l10n.mySessionFeesIntro,
                      key: ValueKey(statements.isEmpty ? 'my-fees-none' : 'my-fees-intro'),
                    ),
                    for (final s in statements) ...[const FormGap(), _Month(statement: s)],
                  ],
                ),
              ),
            ),
    );
  }
}

/// One month: its name, the lines and their sum.
class _Month extends StatelessWidget {
  const _Month({required this.statement});

  final MyFeeStatement statement;

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey('my-fees-${statement.id}'),
    child: Padding(
      padding: AppSpacing.gutterAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            appFormatOf(context).dates(DateShape.monthYear).format(statement.periodStart),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const FormGap.small(),
          SessionFeeLines(lines: statement.lines, currency: statement.currency, totalMinor: statement.totalMinor),
        ],
      ),
    ),
  );
}
