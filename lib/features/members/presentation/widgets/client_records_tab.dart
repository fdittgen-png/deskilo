// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- a customer's client records, on the member's record and from the billing customer's: the records the reader
// may open, each opened on its notes (every opening is recorded on the server), and the customer's consents with who
// recorded them. A page closed to the reader says so and nothing more; a failed read is said with its retry, never
// shown as "no record".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/client_consent.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_reads.dart';
import '../../domain/client_record_repository.dart';
import '../../providers/client_record_providers.dart';
import 'client_record_export_form.dart';
import 'client_record_forms.dart';
import 'client_record_reads_list.dart';

/// The client records and consents of the customer [memberId] of [workspaceId], who read them and their export, each for
/// whoever holds its right. What the person may not see is not asked for and not mentioned.
class ClientRecordsTab extends ConsumerWidget {
  const ClientRecordsTab({super.key, required this.workspaceId, required this.memberId, required this.rights});

  final String workspaceId;
  final String memberId;
  final ClientRecordRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListView(
      key: const ValueKey('client-records'),
      padding: AppSpacing.lgAll,
      children: [
        ListTile(
          title: Text(l10n.featureClientRecordsTitle, style: Theme.of(context).textTheme.titleMedium),
          trailing: HelpDot(l10n.featureClientRecordsTitle, anchor: HelpAnchor.clientRecords),
        ),
        if (rights.seesRecords) ...[
          _Records(workspaceId: workspaceId, memberId: memberId, rights: rights),
          const Divider(),
          _Consents(workspaceId: workspaceId, memberId: memberId, rights: rights),
          if (rights.canAudit || rights.canExport) const Divider(),
        ],
        if (rights.canAudit)
          ListTile(
            key: const ValueKey('client-record-reads-open'),
            leading: const Icon(Icons.visibility_outlined),
            title: Text(l10n.clientRecordReadsOpen),
            subtitle: Text(l10n.clientRecordReadsHint),
            onTap: () => showClientRecordReads(
              context,
              workspaceId,
              by: ClientRecordReadsBy.client,
              id: memberId,
              title: l10n.clientRecordReadsOpen,
            ),
          ),
        if (rights.canExport)
          ListTile(
            key: const ValueKey('client-record-export-open'),
            leading: const Icon(Icons.download_outlined),
            title: Text(l10n.clientRecordExportOpen),
            onTap: () => showClientRecordExport(context, workspaceId, memberId),
          ),
      ],
    );
  }
}

/// The client's records the reader may open, and the way to a new one.
class _Records extends ConsumerWidget {
  const _Records({required this.workspaceId, required this.memberId, required this.rights});

  final String workspaceId;
  final String memberId;
  final ClientRecordRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return switch (ref.watch(clientRecordsOfProvider(workspaceId, memberId))) {
      AsyncValue(hasValue: true, :final value?) => Column(children: [
        if (value.isEmpty) Text(l10n.clientRecordsEmpty, key: const ValueKey('client-records-empty')),
        for (final r in value) _RecordTile(workspaceId: workspaceId, summary: r, canWrite: rights.canWrite),
        if (rights.canWrite)
          ListTile(
            key: const ValueKey('client-records-new'),
            leading: const Icon(Icons.add),
            title: Text(l10n.clientRecordsNew),
            onTap: () => showClientRecordCreate(context, workspaceId, memberId),
          ),
      ]),
      AsyncValue(:final error?) =>
        clientRecordReadFailed(l10n, error, onRetry: () => ref.invalidate(clientRecordsOfProvider(workspaceId, memberId))),
      _ => const LoadingView(),
    };
  }
}

/// One record in the list: opened on its notes.
class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.workspaceId, required this.summary, required this.canWrite});

  final String workspaceId;
  final ClientRecordSummary summary;
  final bool canWrite;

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
        builder: (_) => AppDialog(child: ClientRecordNotes(workspaceId: workspaceId, recordId: summary.id, canWrite: canWrite)),
      ),
    );
  }
}

/// One record opened on its notes, with the way to add or correct one.
/// One record's notes, opened from its row; a writer adds a note from here.
@visibleForTesting
class ClientRecordNotes extends ConsumerWidget {
  const ClientRecordNotes({super.key, required this.workspaceId, required this.recordId, required this.canWrite});

  final String workspaceId;
  final String recordId;
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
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
              title: Text(l10n.tillNoteAdd),
              onTap: () => showClientNoteSheet(context, workspaceId, value),
            ),
        ],
      ),
      AsyncValue(:final error?) => clientRecordReadFailed(l10n, error, onRetry: () => ref.invalidate(clientRecordProvider(workspaceId, recordId))),
      _ => const LoadingView(),
    };
  }
}

/// The customer's consents, latest first, each saying who recorded it.
class _Consents extends ConsumerWidget {
  const _Consents({required this.workspaceId, required this.memberId, required this.rights});

  final String workspaceId;
  final String memberId;
  final ClientRecordRights rights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final byStaff = !rights.isCustomer;
    final mayRecord = rights.isCustomer || rights.canRecordConsent;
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
        clientRecordReadFailed(l10n, error, onRetry: () => ref.invalidate(clientConsentsOfProvider(workspaceId, memberId))),
      _ => const LoadingView(),
    };
  }
}

/// The client records of [memberId] as a dialog, for a record of another feature.
Future<void> showClientRecordsSheet(
  BuildContext context, {
  required String workspaceId,
  required String memberId,
  required ClientRecordRights rights,
}) => showAppDialog<void>(
  context: context,
  builder: (_) => AppDialog(child: ClientRecordsTab(workspaceId: workspaceId, memberId: memberId, rights: rights)),
);
