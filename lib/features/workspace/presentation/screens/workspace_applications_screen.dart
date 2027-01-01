// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/workspace_application.dart';
import '../../providers/workspace_application_providers.dart';
import '../application_status_label.dart';
import '../widgets/workspace_application_thread.dart';

/// Account history: reachable with no active membership, including refusals.
class WorkspaceApplicationsScreen extends ConsumerStatefulWidget {
  const WorkspaceApplicationsScreen({super.key});
  @override
  ConsumerState<WorkspaceApplicationsScreen> createState() =>
      _ApplicationsState();
}

class _ApplicationsState extends ConsumerState<WorkspaceApplicationsScreen> {
  String? _account;
  final _pages = <ApplicationCursor>[];

  void _open(WorkspaceApplication application, String account) =>
      showTask<void>(
        context,
        size: TaskSize.standard,
        builder: (_) => WorkspaceApplicationThread(
          application: application,
          account: account,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(authStateProvider).value;
    if (_account != account) {
      _account = account;
      _pages.clear();
    }
    final l10n = context.l10n;
    final provider = workspaceApplicationsProvider(before: _pages.lastOrNull);
    final applications = ref.watch(provider);
    final rows = applications.recordRows;
    final format = appFormatOf(context);
    String date(WorkspaceApplication a) =>
        format.dates(DateShape.date).format(format.wall(a.createdAt));
    // #4795 -- a Records page: the person's requests in a table, each opening its thread on the task surface.
    return MasterListPage(
      title: l10n.applicationsTitle,
      intro: l10n.applicationDiscussionHint,
      actions: [
        IconButton(
          key: const ValueKey('workspace-applications-pending-approval-refresh'),
          tooltip: l10n.invoiceIssueCheckAgain,
          onPressed: () => ref.invalidate(provider),
          icon: const Icon(Icons.refresh),
        ),
      ],
      table: account == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: RecordsTable<WorkspaceApplication>(
                    tableId: 'workspace-applications',
                    rows: rows,
                    state: applications.recordsState,
                    error: applications.error,
                    onRetry: () => ref.invalidate(provider),
                    complete: rows.length < 50,
                    keyOf: (a) => a.id,
                    searchText: (a) =>
                        '${a.workspaceName} ${a.applicantName} ${applicationStatusLabel(l10n, a)}',
                    onOpen: (a) => _open(a, account),
                    empty: Center(child: Text(l10n.applicationsEmpty)),
                    columns: [
                      RecordColumn(
                        id: 'workspace',
                        label: l10n.applicationsColumnWorkspace,
                        flex: 3,
                        hideable: false,
                        sortKey: (a) => a.workspaceName,
                        cell: (_, a) => Text(
                          a.workspaceName,
                          key: ValueKey('application-${a.id}'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      RecordColumn(
                        id: 'state',
                        label: l10n.masterListState,
                        kind: RecordColumnKind.state,
                        rank: 0,
                        flex: 2,
                        sortKey: (a) => applicationStatusLabel(l10n, a),
                        cell: (_, a) => Text(applicationStatusLabel(l10n, a)),
                      ),
                      RecordColumn(
                        id: 'date',
                        label: l10n.applicationsColumnDate,
                        kind: RecordColumnKind.date,
                        rank: 1,
                        staysBeside: false,
                        sortKey: (a) => a.createdAt,
                        cell: (_, a) => Text(date(a)),
                      ),
                    ],
                    cardBuilder: (context, a) =>
                        RecordCard<WorkspaceApplication>(
                          key: ValueKey('application-${a.id}'),
                          row: a,
                          title: a.workspaceName,
                          subtitle: [
                            if (!a.isApplicant) a.applicantName,
                            applicationStatusLabel(l10n, a),
                            date(a),
                          ].where((value) => value.isNotEmpty).join(' · '),
                        ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      key: const ValueKey('workspace-applications-chevron-left'),
                      tooltip:
                          MaterialLocalizations.of(context).previousPageTooltip,
                      onPressed: _pages.isEmpty
                          ? null
                          : () => setState(_pages.removeLast),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      key: const ValueKey('workspace-applications-chevron-right'),
                      tooltip: MaterialLocalizations.of(context).nextPageTooltip,
                      onPressed: rows.length < 50
                          ? null
                          : () => setState(() => _pages.add(rows.last.cursor)),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
