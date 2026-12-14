// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- a customer's client records, on the member's record and from the billing customer's: the records the reader
// may open, each opened on its notes (every opening is recorded on the server), and the customer's consents with who
// recorded them. A page closed to the reader says so and nothing more; a failed read is said with its retry, never
// shown as "no record".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/app_failure_from.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/client_consent.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_repository.dart';
import '../../providers/client_record_providers.dart';
import 'client_record_forms.dart';

/// Whether [error] is the server saying the page is closed to the reader.
bool _closed(Object error) => switch (appFailureFrom(error)) {
  Refusal(:final code, :final details) => ClientRecordRefusal.of(code, details) == ClientRecordRefusal.closed,
  _ => false,
};

/// A read that failed: closed in those words, anything else with its retry.
Widget _failed(AppLocalizations l10n, Object error, VoidCallback retry) => _closed(error)
    ? Padding(padding: AppSpacing.lgAll, child: Text(l10n.clientRecordsClosed, key: const ValueKey('client-records-closed')))
    : Padding(padding: AppSpacing.lgAll, child: ReadFailureBanner(error: error, onRetry: retry));

/// The client records and consents of the customer [memberId] of [workspaceId].
class ClientRecordsTab extends ConsumerWidget {
  const ClientRecordsTab({super.key, required this.workspaceId, required this.memberId});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final records = ref.watch(clientRecordsOfProvider(workspaceId, memberId));
    return ListView(
      key: const ValueKey('client-records'),
      padding: AppSpacing.lgAll,
      children: [
        ListTile(
          title: Text(l10n.clientRecordsTitle, style: Theme.of(context).textTheme.titleMedium),
          trailing: HelpDot(l10n.clientRecordsTitle, anchor: HelpAnchor.clientRecords),
        ),
        switch (records) {
          AsyncValue(hasValue: true, :final value?) => Column(children: [
            if (value.isEmpty) Text(l10n.clientRecordsEmpty, key: const ValueKey('client-records-empty')),
            for (final r in value) _RecordTile(workspaceId: workspaceId, summary: r),
            if (held.contains(WorkspacePermission.writeClientRecords))
              ListTile(
                key: const ValueKey('client-records-new'),
                leading: const Icon(Icons.add),
                title: Text(l10n.clientRecordsNew),
                onTap: () => showClientRecordCreate(context, workspaceId, memberId),
              ),
          ]),
          AsyncValue(:final error?) =>
            _failed(l10n, error, () => ref.invalidate(clientRecordsOfProvider(workspaceId, memberId))),
          _ => const LoadingView(),
        },
        const Divider(),
        _Consents(workspaceId: workspaceId, memberId: memberId),
      ],
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.workspaceId, required this.summary});

  final String workspaceId;
  final ClientRecordSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('client-record-${summary.id}'),
      leading: Icon(summary.category == ClientRecordCategory.sensitive ? Icons.lock_outline : Icons.description_outlined),
      title: Text(summary.purpose),
      subtitle: Text([
        if (summary.category == ClientRecordCategory.sensitive) l10n.clientRecordSensitive,
        if (summary.state == ClientRecordState.archived) l10n.clientRecordArchived,
        if (summary.reviewNeeded) l10n.clientRecordReviewNeeded,
      ].join(' · ')),
      onTap: () => showAppDialog<void>(
        context: context,
        builder: (_) => Dialog(child: _RecordNotes(workspaceId: workspaceId, recordId: summary.id)),
      ),
    );
  }
}

/// One record opened on its notes, with the way to add or correct one.
class _RecordNotes extends ConsumerWidget {
  const _RecordNotes({required this.workspaceId, required this.recordId});

  final String workspaceId;
  final String recordId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final canWrite = ref.watch(myPermissionsProvider).contains(WorkspacePermission.writeClientRecords);
    return switch (ref.watch(clientRecordProvider(workspaceId, recordId))) {
      AsyncValue(hasValue: true, :final value?) => ListView(
        key: ValueKey('client-record-notes-$recordId'),
        shrinkWrap: true,
        padding: AppSpacing.lgAll,
        children: [
          Text(value.summary.purpose, style: Theme.of(context).textTheme.titleMedium),
          if (value.notes.isEmpty) Text(l10n.clientRecordNotesNone),
          for (final n in value.notes)
            ListTile(
              key: ValueKey('client-note-${n.noteId}'),
              leading: n.category == ClientRecordCategory.sensitive ? const Icon(Icons.lock_outline) : null,
              title: Text(n.body),
              onTap: canWrite ? () => showClientNoteSheet(context, workspaceId, value, note: n) : null,
            ),
          if (canWrite && value.summary.state == ClientRecordState.active)
            ListTile(
              key: const ValueKey('client-note-add'),
              leading: const Icon(Icons.add),
              title: Text(l10n.clientRecordNoteAdd),
              onTap: () => showClientNoteSheet(context, workspaceId, value),
            ),
        ],
      ),
      AsyncValue(:final error?) => _failed(l10n, error, () => ref.invalidate(clientRecordProvider(workspaceId, recordId))),
      _ => const LoadingView(),
    };
  }
}

/// The customer's consents, latest first, each saying who recorded it.
class _Consents extends ConsumerWidget {
  const _Consents({required this.workspaceId, required this.memberId});

  final String workspaceId;
  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final byStaff = ref.watch(myMemberProvider).value?.id != memberId;
    final mayRecord = !byStaff || ref.watch(myPermissionsProvider).contains(WorkspacePermission.recordClientConsent);
    return switch (ref.watch(clientConsentsOfProvider(workspaceId, memberId))) {
      AsyncValue(hasValue: true, :final value?) => Column(
        key: const ValueKey('client-consents'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.clientConsentsTitle, style: Theme.of(context).textTheme.titleMedium),
          if (value.isEmpty) Text(l10n.clientConsentsNone),
          for (final c in [...value]..sort((a, b) => b.version.compareTo(a.version)))
            ListTile(
              key: ValueKey('client-consent-${c.purpose}-${c.version}'),
              // the decision in force: the latest of its purpose, given, for its document version
              leading: c.version == latestConsent(value, c.purpose)?.version &&
                      consentGives(value, c.purpose, c.documentVersion)
                  ? const Icon(Icons.check_circle_outline)
                  : null,
              title: Text(l10n.clientConsentLine(c.purpose, c.documentVersion, consentDecisionText(l10n, c.decision))),
              subtitle: Text(c.source == ConsentSource.staff
                  ? l10n.clientConsentByStaff(c.evidence ?? '')
                  : l10n.clientConsentBySubject),
            ),
          if (mayRecord)
            ListTile(
              key: const ValueKey('client-consent-record'),
              leading: const Icon(Icons.how_to_reg_outlined),
              title: Text(l10n.clientConsentRecord),
              onTap: () => showClientConsentSheet(context, workspaceId, memberId, byStaff: byStaff, consents: value),
            ),
        ],
      ),
      AsyncValue(:final error?) =>
        _failed(l10n, error, () => ref.invalidate(clientConsentsOfProvider(workspaceId, memberId))),
      _ => const LoadingView(),
    };
  }
}

/// The client records of [memberId] as a dialog, for a record of another feature.
Future<void> showClientRecordsSheet(BuildContext context, {required String workspaceId, required String memberId}) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => Dialog(child: ClientRecordsTab(workspaceId: workspaceId, memberId: memberId)),
    );
