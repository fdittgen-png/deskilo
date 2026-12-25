// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows behind a figure of the classes: the classes themselves, or the documents, payments and used places of an amount. More are read when asked; a failure is never an empty list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/kpi_classes.dart';
import '../../domain/kpi_contract.dart';
import '../../domain/kpi_not_here.dart';
import '../../domain/kpi_session_sales.dart';
import '../../domain/session_kpi_rows.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/session_rows_providers.dart';
import '../../providers/workspace_providers.dart';
import 'bi_module_section.dart' show biModuleViews, biMoneyCell;

/// The rows [question] asks for.
class BiSessionRows extends ConsumerWidget {
  const BiSessionRows({super.key, required this.question});

  final SessionRowsQuestion question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = sessionRowsProvider(question);
    return switch (ref.watch(read)) {
      AsyncData(:final value) => _list(context, ref, value),
      // #4414 kept: a refusal in its own words, and no Try again where asking again changes nothing
      AsyncError(error: KpiForbidden()) => Text(
        question.metricId == sessionsValueKpiId ? l10n.sessionRowsPeople : l10n.biForbidden,
        key: const ValueKey('session-rows-forbidden'),
      ),
      AsyncError(error: KpiNotHere()) => Text(l10n.sessionSalesNotHere, key: const ValueKey('session-rows-not-here')),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('session-rows-retry'),
        onRetry: () => ref.invalidate(read),
      ),
      _ => const LoadingView(),
    };
  }

  /// The rows of [read], with what is still to come under them.
  Widget _list(BuildContext context, WidgetRef ref, SessionRowsRead read) {
    final l10n = context.l10n;
    if (read.withheld) return Text(l10n.biSessionsFewCustomers, key: const ValueKey('session-rows-withheld'));
    if (read.rows.isEmpty) return Text(l10n.sessionRowsNone, key: const ValueKey('session-rows-none'));
    final mayOpen = ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewRoster);
    void more() => ref.read(sessionRowsProvider(question).notifier).more();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in read.rows.indexed) ...[
          _SessionRowTile(key: ValueKey('session-row-$i'), row: row, metricId: question.metricId, mayOpen: mayOpen),
          if (read.fees[i] case final fee?) _ClassFeeLine(key: ValueKey('session-row-fee-${row.sessionId}'), row: row, fee: fee),
        ],
        if (read.failure case final failure?)
          ReadFailureBanner(error: failure, retryKey: const ValueKey('session-rows-more-retry'), onRetry: more)
        else if (read.reading)
          const LinearProgressIndicator()
        else if (read.next != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('session-rows-more'),
              onPressed: more,
              child: Text(l10n.sessionRowsMore),
            ),
          ),
      ],
    );
  }
}

/// The fee of the class of [row], once behind the places that make its worth: a line of its own, taken off nothing.
class _ClassFeeLine extends StatelessWidget {
  const _ClassFeeLine({super.key, required this.row, required this.fee});

  final SessionFigureRow row;
  final SessionClassFee fee;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
      title: Text(l10n.labelWithValue(l10n.sessionRowsFee, biMoneyCell(fee.minor, format.locale, fee.currency))),
      subtitle: Text(
        ['${format.date(row.at)}, ${format.time(row.at)}', row.service].where((s) => s.isNotEmpty).join(' · '),
      ),
    );
  }
}

/// One row; it opens its class where there is one and the reader [mayOpen] it.
class _SessionRowTile extends StatelessWidget {
  const _SessionRowTile({super.key, required this.row, required this.metricId, required this.mayOpen});

  final SessionFigureRow row;
  final String metricId;
  final bool mayOpen;

  /// What the class adds to the figure, in the words of its card.
  String _part(SessionHeldRow r, AppLocalizations l10n) {
    final part = r.partOf(metricId);
    if (metricId == fillRateKpiId) return l10n.biSessionsPlacesTaken('${part.above}', '${part.below}');
    final marked = r.came + r.notCome > 0;
    if ((metricId == attendanceKpiId || metricId == noShowsKpiId) && !marked) return l10n.biSessionsNothingMarked;
    if (metricId == attendanceKpiId) return l10n.biSessionsCame('${part.above}', '${part.below}');
    return l10n.labelWithValue(biModuleViews[metricId]!.title(l10n), '${part.above}');
  }

  /// What was sold, in the app's words; null for a word of the server this app does not know.
  static String? _kind(SessionSaleKind kind, AppLocalizations l10n) => switch (kind) {
    SessionSaleKind.pass => l10n.sessionRowsPass,
    SessionSaleKind.place => l10n.sessionRowsPlace,
    SessionSaleKind.course => l10n.sessionRowsCourse,
    SessionSaleKind.appointment => l10n.lexiconWordAppointment,
    SessionSaleKind.membership => l10n.sessionRowsMembership,
    SessionSaleKind.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final when = switch (row) {
      SessionSaleRow(dayOnly: true) => format.date(row.at),
      _ => '${format.date(row.at)}, ${format.time(row.at)}',
    };
    final (title, facts) = switch (row) {
      final SessionHeldRow r => (
        [r.service, when].where((s) => s.isNotEmpty).join(' · '),
        [_part(r, l10n), r.room, for (final t in r.teachers) t.name, if (r.teachersWithheld) l10n.biSessionsOthers],
      ),
      final SessionSaleRow r => (
        biMoneyCell(r.amountMinor, format.locale, r.currency),
        [when, _kind(r.kind, l10n), r.service, r.number, if (r.open) l10n.sessionRowsOpen],
      ),
    };
    final id = row.sessionId;
    final opens = mayOpen && id != null;
    return ListTile(
      key: ValueKey('session-row-open-${id ?? ''}'),
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(facts.nonNulls.where((s) => s.isNotEmpty).join(' · ')),
      trailing: opens ? const Icon(Icons.chevron_right) : null,
      onTap: opens ? () => context.push(Routes.sessionRosterOf(id)) : null,
    );
  }
}
