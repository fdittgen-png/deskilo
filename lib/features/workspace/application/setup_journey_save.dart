// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/feature_flags_write.dart';
import '../domain/local_setup.dart';
import '../domain/payment_instructions.dart';
import '../domain/setup_journey.dart';
import '../domain/setup_level_change.dart';
import '../domain/setup_levels.dart';
import '../domain/workspace_xml.dart';
import '../providers/local_setup_providers.dart';
import '../providers/workspace_providers.dart';

/// #2868 — remembers the [answers] and the [levels] the owner applied, as
/// one write against the journey version the screen read
/// ([expectedVersion], null when none was saved). Throws
/// `SetupJourneyConflict` when another configurer saved meanwhile; the
/// journey is read again either way, so the screen shows what is stored.
Future<void> saveSetupJourney(
  WidgetRef ref, {
  required String workspaceId,
  required SetupAnswers answers,
  required SetupLevelVector levels,
  required int? expectedVersion,
  SetupProvenance? provenance,
}) async {
  try {
    await ref
        .read(localSetupRepositoryProvider)
        .saveSetupJourney(
          workspaceId,
          answers: answers,
          levels: levels,
          expectedVersion: expectedVersion,
          requestId: newRequestId(),
          provenance: provenance,
        );
  } finally {
    ref.invalidate(setupJourneyProvider(workspaceId));
  }
}

/// #3713 -- [change] and the [journey] as one change, on a server that
/// writes them whole (1175): true once both are written. Nothing is written when either moved: [FeatureFlagsConflict]
/// names the moved features, [SetupJourneyConflict] says another configurer saved. Null on a server from before, where
/// the caller writes the features, then the journey. The journey and the spaces are read again either way.
/// The journey a level change is saved with: its answers and levels against the version read, and their sources.
typedef SetupJourneyToSave = ({
  SetupAnswers answers,
  SetupLevelVector levels,
  int? expectedVersion,
  SetupProvenance? provenance,
});

Future<bool?> applySetupLevelsWhole(
  WidgetRef ref, {
  required String workspaceId,
  required SetupLevelChange change,
  required SetupJourneyToSave journey,
}) async {
  final (:answers, :levels, :expectedVersion, :provenance) = journey;
  try {
    final applied = await ref.read(localSetupRepositoryProvider).applySetupLevelsWhole(workspaceId, (
      flags: change.flags,
      expected: change.expected,
      answers: answers,
      levels: levels,
      expectedVersion: expectedVersion,
      requestId: newRequestId(),
      provenance: provenance,
    ));
    return switch (applied.outcome) {
      SetupLevelsOutcome.applied => true,
      SetupLevelsOutcome.flagsMoved => throw FeatureFlagsConflict(applied.moved),
      SetupLevelsOutcome.journeyMoved =>
        throw const SetupJourneyConflict('${SetupJourneyConflict.messagePrefix} another configurer saved meanwhile'),
      SetupLevelsOutcome.unsupported => null,
    };
  } finally {
    ref
      ..invalidate(setupJourneyProvider(workspaceId))
      ..invalidate(myWorkspacesProvider);
  }
}

/// #3713 -- the settings of an imported workspace file ([data]: its locale and payment instructions; [flags]: its
/// features) and, when [profileXml] carries one, the journey of its profile, as one change. True once all are written;
/// false on a server from before, where the caller writes them one after the other. A refused part is thrown as the
/// server refused it, every part left as it was. The journey is read again either way.
Future<bool> importSettingsWhole(
  WidgetRef ref,
  String workspaceId,
  WorkspaceXmlData data,
  Map<String, bool> flags,
  String? profileXml,
) async {
  final profile = profileXml == null ? null : SetupProfile.fromWorkspaceXml(profileXml);
  final read = profile == null ? null : await ref.read(localSetupRepositoryProvider).setupJourney(workspaceId);
  try {
    return await ref.read(workspaceRepositoryProvider).importSettingsWhole(workspaceId, (
      countryCode: data.settings.countryCode,
      currencyCode: data.settings.currencyCode,
      timezone: data.settings.timezone,
      paymentInstructions: PaymentInstructions.fromDb(data.settings.paymentInstructions),
      flags: flags,
      profile: profile,
      expectedVersion: read?.version,
      requestId: newRequestId(),
    ));
  } finally {
    ref.invalidate(setupJourneyProvider(workspaceId));
  }
}

/// #2868 — the workspace import keeps the `<profile>` of an imported
/// workspace file as the workspace's journey: one save against the
/// version read just before. A file without a profile leaves the journey
/// as it is. Answers someone else saved in between are kept, not
/// overwritten: the import's features are applied either way.
Future<void> saveImportedSetupProfile(
  WidgetRef ref, {
  required String workspaceId,
  required String xml,
}) async {
  final profile = SetupProfile.fromWorkspaceXml(xml);
  if (profile == null) return;
  // #3704 -- an addition a newer page wrote is not dropped silently: its features came with the file
  if (profile.unsupportedAdditions case final unknown when unknown.isNotEmpty) {
    TraceLogger.instance.warn('workspace', 'imported setup profile names additions this app does not know: $unknown');
  }
  final read = await ref
      .read(localSetupRepositoryProvider)
      .setupJourney(workspaceId);
  try {
    await saveSetupJourney(
      ref,
      workspaceId: workspaceId,
      answers: profile.answers,
      levels: profile.levels,
      expectedVersion: read?.version,
      // #3703 -- a file proves no business: its sources are offered for confirmation, never taken as said here
      provenance: profile.provenance.asImported,
    );
  } on SetupJourneyConflict catch (e, st) {
    TraceLogger.instance.warn(
      'workspace',
      'imported setup profile not kept: answers saved meanwhile',
      error: e,
      stackTrace: st,
    );
  }
}
