// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1280 S3 — publishing this workspace as a template (ADR 0024: the sheet
// says what was chosen; this decides the request and what it makes stale).
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';

import '../domain/configuration_field.dart';
import '../domain/template_publication.dart';
import '../domain/workspace_template.dart';
import '../providers/workspace_providers.dart';

/// What the whole allow-list would publish — the sheet narrows it by the
/// groups ticked, locally, since the server answered for all of them.
Future<TemplatePublication> publicationPreview(
        WidgetRef ref, String workspaceId) =>
    ref.read(workspaceRepositoryProvider).templatePublicationPreview(workspaceId);

/// The save's explicit opt-in for invitation texts (0279).
@visibleForTesting
const invitationTextsChoice = 'invitation_texts';

/// Whether [error] is the server refusing an invitation text that still
/// names the source space or its people.
bool isInvitationTextRefusal(Object error) =>
    '$error'.contains('invitation text still names');

/// Where the text stands that names a person or holds an address, a number or an account, when the save was refused
/// for it; null when [error] is another failure.
ConfigurationTextPlace? namesAPersonRefusal(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(details), context: DkCode.dkg11);
    return switch (ConfigurationSaveRefusal.fromWire(r.stringOrNull('reason'))) {
      ConfigurationSaveRefusal.namesAPerson => configurationTextPlace(r.stringOr('field')),
      ConfigurationSaveRefusal.unknown => null,
    };
  } on FormatException catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.warn('workspace', 'refusal of a save without a readable detail', error: e, stackTrace: st);
    return null;
  }
}

/// Publishes [name] with the ticked [groups]; every group ticked is sent as
/// null, so a template publishes whatever the server allows today.
Future<void> publishTemplate(
  WidgetRef ref,
  String workspaceId, {
  required String name,
  required String description,
  required TemplateVisibility visibility,
  required List<String> tags,
  required List<String>? groups,
  List<String> allGroups = const [],
  bool invitationTexts = false,
  String? requestId,
}) async {
  // #1656 — invitation texts travel only on this explicit choice (0279),
  // which names every group so the choice is never implied.
  if (invitationTexts) {
    groups = [...(groups ?? allGroups), invitationTextsChoice]..sort();
  }
  await ref.read(workspaceRepositoryProvider).saveWorkspaceAsTemplate(
        workspaceId,
        key: templateKeyFrom(name),
        name: name,
        description: description,
        visibility: visibility,
        tags: tags,
        groups: groups,
        requestId: requestId,
      );
  ref.invalidate(workspaceTemplatesProvider);
}
