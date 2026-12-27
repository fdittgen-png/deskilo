// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/schema_version.dart';
import '../../../core/files/file_saver.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/workspace_time.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/domain/workspace_event.dart';
import '../../events/providers/event_providers.dart';
import '../../money/providers/money_providers.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../profile/domain/profile.dart';
import '../../profile/providers/profile_providers.dart';
import '../../reservations/providers/reservation_providers.dart';
import '../domain/export_unreadable_note.dart';
import '../domain/member.dart';
import '../domain/workspace.dart';
import '../domain/workspace_excel.dart';
import '../domain/workspace_export_bundle.dart';
import '../domain/workspace_export_labels.dart';
import '../providers/received_invoices_seam.dart';
import '../providers/workspace_files_providers.dart';
import '../providers/workspace_providers.dart';
import 'workspace_export_words.dart';

/// Gathers everything the workbook needs and hands the bytes to the
/// local-save seam (#395). Orchestration only — the tab layout lives in
/// [buildWorkspaceExcelExport], the ZIP and its manifest in
/// [buildWorkspaceExportZip] (#1310), so both stay pure and testable
/// without a widget in sight.
Future<void> exportWorkspaceExcel(
  BuildContext context,
  WidgetRef ref,
  Workspace workspace,
) async {
  final l10n = context.l10n;
  await runGuarded(
    context,
    domain: 'workspace',
    message: 'excel data export failed',
    errorText:
        l10n.workspaceGenericError,
    action: () async {
      final levels = await ref.read(levelsProvider.future);
      final plans = {
        for (final level in levels)
          level.id: await ref.read(floorPlanProvider(level.id).future),
      };
      final members = await ref.read(workspaceMembersProvider.future);
      final profiles = await ref
          .read(memberProfileRepositoryProvider)
          .fetchProfiles(workspace.id, accountIdsOf(members));
      final eInvoices = ref.read(eInvoiceTransmissionsProvider);
      final invoiceQueries = ref.read(invoiceQueriesProvider);
      final events = await ref
          .read(eventRepositoryProvider)
          .fetchEvents(workspace.id, limit: 0);
      final features = await ref.read(enabledFeaturesProvider.future);
      final transmissions =
          await eInvoices.fetchInvoiceTransmissions(workspace.id);

      final profilesByUserId = <String, Profile>{
        for (final p in profiles) p.id: p,
      };
      final ledger = await ref
          .read(memberAccountQueriesProvider)
          .fetchWorkspaceLedger(workspace.id);
      final invoices = await invoiceQueries.fetchInvoices(workspace.id);
      // #2860 — every decision taken on every event, for the Decisions tab.
      final decisions = await ref
          .read(eventRepositoryProvider)
          .fetchDecisions(workspace.id, [for (final e in events) e.id]);
      final bookings = await ref.read(reservationRepositoryProvider).fetchAllForExportRead(workspace.id);
      final sheets = withLedgerNote(withBookingsNote([
        ...buildWorkspaceExcelExport(
        workspace: workspace,
        enabledFeatures: {for (final f in features) f.dbKey},
        levels: levels,
        plansByLevel: plans,
        people: (members: members, profilesByUserId: profilesByUserId, paymentTermProfiles: await _memberTermProfiles(ref, workspace.id)),
        bookings: (rows: bookings.rows, rentInvoices: await _rentInvoices(ref, workspace.id, bookings.rows.map((b) => b.id).toList())),
        ledger: ledger,
        pendingEvents: [
          for (final e in events)
            if (e.status == EventStatus.pending) e,
        ],
        paymentIntents: await ref.read(paymentGatewayRepositoryProvider).fetchPaymentIntents(workspace.id),
        services:
            await ref.read(commercialTermsProvider).fetchServices(workspace.id, includeInactive: true),
        invoices: invoices,
        transmissionsByInvoice: {
          for (final entry in transmissions.entries)
            entry.key: entry.value.sentAt,
        },
      ),
        ...buildWorkspaceExcelDetailSheets(WorkspaceExportDetails(
          workspace: workspace,
          levels: levels,
          plansByLevel: plans,
          memberName: workspaceMemberNames(members, profilesByUserId),
          ledger: ledger,
          events: events,
          decisions: {
            for (final MapEntry(:key, :value) in decisions.entries)
              key: [
                for (final x in value)
                  (
                    memberId: x.memberId,
                    accept: x.accept,
                    bySystem: x.decidedBySystem,
                    at: x.decidedAt, reason: x.reason, // the words of a decline
                  ),
              ],
          },
          invoices: invoices,
        )),
        // #2860 — the tables the app holds no model of, one sheet each.
        ...exportedTableSheets(
          await ref
              .read(workspaceFilesRepositoryProvider)
              .fetchRecords(workspace.id),
          currencyCode: workspace.currencyCode,
        ),
      ], bookings.unreadable, l10n.workspaceExportUnreadableBookings), ledgerLeftOut('ws:${workspace.id}'), l10n.workspaceExportUnreadableLedger); // #3913

      // #1310 — the space's own stored files travel with its rows. A
      // file that cannot be read fails the export: a copy that silently
      // lacks a plan background is the short export this issue is about.
      final filesRepo = ref.read(workspaceFilesRepositoryProvider);
      final files = <ExportedFile>[
        for (final path in await filesRepo.listFiles(workspace.id))
          (path: path, bytes: await filesRepo.download(workspace.id, path)),
      ];
      final received = await ref.read(receivedInvoicesForExportProvider)(workspace.id, l10n);
      final schemaVersion = await _schemaVersion(ref);

      final now = ref.read(clockProvider).now();
      final stamp = now.toIso8601String().substring(0, 10);
      // #2861 — the reader's workbook: an About sheet first, then every
      // sheet in their words; the ZIP's data/ keeps the stable keys.
      final localized = localizeExportSheets(sheets, workspaceExportLabels(l10n));
      final zip = buildWorkspaceExportZip(
        workspaceId: workspace.id,
        schemaVersion: schemaVersion,
        createdAt: now,
        sheets: [
          exportAboutSheet(
            labels: workspaceExportLabels(l10n).about,
            workspaceName: workspace.name,
            generatedAt: WorkspaceTime.wall(now),
            timeZone: workspace.timezone,
            currency: workspace.currencyCode,
            schemaVersion: schemaVersion,
            sheets: localized,
          ),
          ...localized,
        ],
        files: ExportedFiles(stored: files, received: received),
        dataSheets: sheets,
      );
      final path = await ref.read(fileSaverProvider)(
        bytes: zip,
        fileName: 'deskilo-export-${workspace.inviteCode}-$stamp.zip',
      );
      // #1636 — a saved export is the recovery evidence the readiness
      // checklist reads; a failed or cancelled save records nothing. The
      // export itself succeeded, so a failed record only warns.
      if (path != null) {
        final evidence = workspaceExportEvidence(zip: zip, sheets: sheets);
        try {
          await filesRepo.recordExport(
            workspace.id,
            sha256: evidence.sha256,
            rowCount: evidence.rowCount,
          );
        } on Object catch (e, st) {
          TraceLogger.instance.warn('workspace',
              'export: saved, but its recovery evidence was not recorded',
              error: e, stackTrace: st);
        }
      }
      if (!context.mounted) return;
      _sayExported(context, l10n, path, sayMissing: received.sayMissing);
    },
  );
}

/// Tells the person where the export was saved ([path], null when it was not), and whether received invoices are missing
/// from it.
void _sayExported(BuildContext context, AppLocalizations l10n, String? path, {required bool sayMissing}) {
  if (path == null) return AppSnack.error(context, l10n.commonSaveFailed);
  AppSnack.success(context, l10n.commonSavedTo(path));
  if (sayMissing) AppSnack.info(context, l10n.workspaceExportOriginalsMissing);
}

/// Which schema the rows of the export came from; null, and not a guess, where that cannot be read.
Future<int?> _schemaVersion(WidgetRef ref) async {
  try {
    return await ref.read(schemaVersionSourceProvider).read();
  } on SchemaVersionUnavailable catch (e, st) {
    TraceLogger.instance.warn('workspace', 'export: schema version unreadable, manifest records null', error: e, stackTrace: st);
    return null;
  }
}

/// #2862 — the rows the workbook's sheets are written from, as the data
/// report reads them.
///
/// #3884 -- with how many bookings could not be read: a report counting
/// bookings without some of them is wrong, so the caller refuses it.
Future<({WorkspaceExportDetails details, int unreadable})>
    readDataReportDetails(WidgetRef ref, Workspace workspace) async {
  final levels = await ref.read(levelsProvider.future);
  final invoices = ref.read(invoiceQueriesProvider);
  final bookings = await ref
      .read(reservationRepositoryProvider)
      .fetchAllForExportRead(workspace.id);
  return (unreadable: bookings.unreadable, details: WorkspaceExportDetails(
    workspace: workspace,
    levels: levels,
    plansByLevel: {
      for (final level in levels)
        level.id: await ref.read(floorPlanProvider(level.id).future),
    },
    memberName: await ref.read(memberNamesProvider.future),
    ledger: await ref
        .read(memberAccountQueriesProvider)
        .fetchWorkspaceLedger(workspace.id),
    events: const [],
    decisions: const {},
    invoices: await invoices.fetchInvoices(workspace.id),
    members: (await ref.read(workspaceMembersProvider.future)).withJoined,
    reservations: bookings.rows,
    invoiceMatches: await invoices.fetchInvoiceMatches(workspace.id),
  ));
}

/// #4522 -- the payment-term profile each member names, by its code: the profile's identity in any installation.
Future<Map<String, String>> _memberTermProfiles(WidgetRef ref, String workspaceId) async {
  final repository = ref.read(paymentTermProfileRepositoryProvider);
  final codes = {for (final p in await repository.profiles(workspaceId)) p.id: p.code};
  return {for (final e in (await repository.memberProfiles(workspaceId)).entries) e.key: ?codes[e.value]};
}

/// The number of the invoice the rent of each of the [bookingIds] stands on, by booking; a credited one is no longer named.
Future<Map<String, String>> _rentInvoices(WidgetRef ref, String workspaceId, List<String> bookingIds) async {
  if (bookingIds.isEmpty) return const {};
  final rents = await ref.read(rentalChargeRepositoryProvider).onInvoice(workspaceId, reservationIds: bookingIds);
  return {
    for (final rent in rents)
      if (rent.reservationId case final booking? when !rent.credited) booking: rent.invoiceNumber,
  };
}
