// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who read a client's record, from the client's tab: the reads newest first and a page at a time, each with who, when,
// on what ground, what was opened and how much; from a row, what that reader read. The list says nothing of what a
// record holds and opens none.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/client_record_commands.dart';
import '../../domain/client_record_reads.dart';
import '../../providers/client_record_providers.dart';

/// A read of the client records that failed: a page closed to the person in those words and nothing more, anything else
/// with its [retry].
Widget clientRecordReadFailed(AppLocalizations l10n, Object error, VoidCallback retry) => Padding(
  padding: AppSpacing.lgAll,
  child: ClientRecordCommands.isClosed(error)
      ? Text(l10n.clientRecordsClosed, key: const ValueKey('client-records-closed'))
      : ReadFailureBanner(error: error, onRetry: retry),
);

/// What was opened, in words.
String _kindText(AppLocalizations l10n, ClientRecordReadKind kind) => switch (kind) {
  ClientRecordReadKind.record => l10n.clientRecordReadKindRecord,
  ClientRecordReadKind.records => l10n.clientRecordReadKindRecords,
  ClientRecordReadKind.consents => l10n.clientRecordReadKindConsents,
  ClientRecordReadKind.export => l10n.clientRecordReadKindExport,
  ClientRecordReadKind.unknown => l10n.clientRecordReadKindUnknown,
};

/// The ground it was open on, in words.
String _groundText(AppLocalizations l10n, ClientRecordGround ground) => switch (ground) {
  ClientRecordGround.administrator => l10n.clientRecordGroundAdministrator,
  ClientRecordGround.author => l10n.clientRecordGroundAuthor,
  ClientRecordGround.assignment => l10n.clientRecordGroundAssignment,
  ClientRecordGround.appointmentUpcoming => l10n.clientRecordGroundAppointmentUpcoming,
  ClientRecordGround.appointmentWindow => l10n.clientRecordGroundAppointmentWindow,
  ClientRecordGround.consentStaff => l10n.clientRecordGroundConsentStaff,
  ClientRecordGround.subject => l10n.clientRecordGroundSubject,
  ClientRecordGround.unknown => l10n.clientRecordGroundUnknown,
};

/// The reader's name, or that their account was erased.
String _readerText(AppLocalizations l10n, ClientRecordRead read) {
  final name = (read.readerName ?? '').trim();
  return name.isEmpty ? l10n.clientRecordReaderErased : name;
}

/// Opens who read the record of the client [memberId].
Future<void> showClientRecordReads(BuildContext context, String workspaceId, String memberId) => _show(
  context,
  ClientRecordReadsList(
    workspaceId: workspaceId,
    by: ClientRecordReadsBy.client,
    id: memberId,
    title: context.l10n.clientRecordReadsOpen,
  ),
);

/// Opens [list] in a dialog over the page.
Future<void> _show(BuildContext context, ClientRecordReadsList list) =>
    showAppDialog<void>(context: context, builder: (_) => AppDialog(child: list));

/// The reads of one client's record, or those of one reader, under [title].
class ClientRecordReadsList extends ConsumerWidget {
  const ClientRecordReadsList({
    super.key,
    required this.workspaceId,
    required this.by,
    required this.id,
    required this.title,
  });

  final String workspaceId;
  final ClientRecordReadsBy by;

  /// The client's or the reader's member id, as [by] says.
  final String id;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = clientRecordReadsProvider(workspaceId, by, id);
    final read = ref.watch(provider).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    void again() => ref.invalidate(provider);
    final error = read.error;
    final shown = read.value;
    if (shown == null) return error == null ? const LoadingView() : clientRecordReadFailed(l10n, error, again);
    // the right was taken away between two pages: what was read before goes with it
    final moreError = shown.moreError;
    if (moreError != null && ClientRecordCommands.isClosed(moreError)) {
      return clientRecordReadFailed(l10n, moreError, again);
    }
    return ListView(
      key: const ValueKey('client-record-reads'),
      shrinkWrap: true,
      padding: AppSpacing.lgAll,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (error != null) clientRecordReadFailed(l10n, error, again),
        if (shown.items.isEmpty) Text(l10n.clientRecordReadsNone, key: const ValueKey('client-record-reads-none')),
        for (final r in shown.items) _ReadTile(workspaceId: workspaceId, read: r, by: by),
        if (moreError != null)
          KeyedSubtree(
            key: const ValueKey('client-record-reads-more-failed'),
            child: clientRecordReadFailed(l10n, moreError, () => ref.read(provider.notifier).more()),
          )
        else if (shown.next != null)
          TextButton(
            key: const ValueKey('client-record-reads-more'),
            onPressed: shown.readingMore ? null : () => ref.read(provider.notifier).more(),
            child: Text(l10n.clientRecordReadsMore),
          ),
      ],
    );
  }
}

/// One read. Beside a client it names the reader and leads to what they read; beside a reader it names the client and
/// leads nowhere, least of all to the record.
class _ReadTile extends ConsumerWidget {
  const _ReadTile({required this.workspaceId, required this.read, required this.by});

  final String workspaceId;
  final ClientRecordRead read;
  final ClientRecordReadsBy by;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reader = _readerText(l10n, read);
    final byClient = by == ClientRecordReadsBy.client;
    return ListTile(
      key: ValueKey('client-record-read-${read.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(byClient ? reader : _clientText(l10n, ref)),
      subtitle: Text([
        appFormatOf(context).dateTime(read.readAt),
        _kindText(l10n, read.kind),
        _groundText(l10n, read.ground),
        if (read.revisions > 0) l10n.clientRecordReadRevisions(read.revisions),
      ].join(' · ')),
      onTap: byClient
          ? () => _show(
              context,
              ClientRecordReadsList(
                workspaceId: workspaceId,
                by: ClientRecordReadsBy.reader,
                id: read.readerMemberId,
                title: l10n.clientRecordReadsOfReader(reader),
              ),
            )
          : null,
    );
  }

  /// The client as the app names them to this person everywhere else; without such a name, a neutral word. The list of
  /// reads itself carries no client's name.
  String _clientText(AppLocalizations l10n, WidgetRef ref) {
    final names = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
    final name = (names?[read.memberId] ?? '').trim();
    return name.isEmpty ? l10n.clientRecordReadsClientUnnamed : name;
  }
}
