// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the short tasks of a customer's client record: open a record, write or correct a note, record a consent.
// Each is a sheet that checks what it can before sending, keeps one attempt (a send repeated after a lost answer is the
// same request), and stays open with the server's reason when it is refused. A refusal never says more than the page
// being closed.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/client_record_commands.dart';
import '../../domain/client_consent.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_repository.dart';
import '../../providers/client_record_providers.dart';

/// The sentence for a command that did not complete; null when it did. [notReached] is said when no answer came, in place
/// of the words for something that was to be saved.
String? clientRecordOutcomeText(AppLocalizations l10n, CommandOutcome<Object?> outcome, {String? notReached}) => switch (outcome) {
  CommandDone() || CommandHeld() => null,
  CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? notReached ?? l10n.clientRecordNotReached,
  CommandRefused() => switch (ClientRecordCommands.refusalOf(outcome)) {
    ClientRecordRefusal.closed => l10n.clientRecordsClosed,
    ClientRecordRefusal.changed => l10n.clientRecordChanged,
    ClientRecordRefusal.policyRequired => l10n.clientRecordPolicyRequired,
    ClientRecordRefusal.archived => l10n.clientRecordArchivedRefusal,
    ClientRecordRefusal.nothingToWithdraw => l10n.clientConsentNothingToWithdraw,
    _ => causeUnknown(l10n, l10n.failureNothingSaved),
  },
};

/// Opens an operational record for the customer [memberId].
Future<void> showClientRecordCreate(BuildContext context, String workspaceId, String memberId) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  return showScopedFormSheet(context, (ref) {
    final fields = FormControllers({'clientRecordPurpose': ''});
    return AppFormSheet(
      title: l10n.clientRecordsNew,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('client-record-create-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text('clientRecordPurpose').isEmpty || fields.text('clientRecordPurpose').length > ClientRecordLimits.purpose)
          'clientRecordPurpose': l10n.clientRecordPurposeRequired,
      },
      onSubmit: () async {
        final outcome = await ref.read(clientRecordCommandsProvider).create(workspaceId,
            memberId: memberId, purpose: fields.text('clientRecordPurpose'),
            category: ClientRecordCategory.operational, attempt: attempt);
        ref.invalidate(clientRecordsOfProvider(workspaceId, memberId));
        return clientRecordOutcomeText(l10n, outcome);
      },
      builder: (context, _) => [
        AppTextField(
          key: const ValueKey('client-record-purpose'),
          controller: fields['clientRecordPurpose'],
          fieldKey: 'clientRecordPurpose',
          label: l10n.clientRecordPurpose,
          maxLength: ClientRecordLimits.purpose,
        ),
      ],
    );
  });
}

/// Writes a note in [record], or corrects [note] over the revision it was read at.
Future<void> showClientNoteSheet(BuildContext context, String workspaceId, ClientRecord record, {ClientNote? note}) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  final noteId = note?.noteId ?? newRequestId();
  var sensitive = note?.category == ClientRecordCategory.sensitive;
  return showScopedFormSheet(context, (ref) {
    final fields = FormControllers({'clientNoteBody': note?.body ?? ''});
    ClientNoteDraft draft() => ClientNoteDraft(
      recordId: record.summary.id,
      noteId: noteId,
      expectedRevision: note?.revision ?? 0,
      category: sensitive ? ClientRecordCategory.sensitive : ClientRecordCategory.operational,
      body: fields['clientNoteBody'].text,
    );
    return AppFormSheet(
      title: note == null ? l10n.tillNoteAdd : l10n.clientRecordNoteEdit,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('client-note-save'),
      onDispose: fields.dispose,
      validate: () => {if (!draft().sendable) 'clientNoteBody': l10n.clientRecordNoteRequired},
      onSubmit: () async {
        final outcome = await ref.read(clientRecordCommandsProvider).writeNote(workspaceId, draft(), attempt: attempt);
        ref.invalidate(clientRecordProvider(workspaceId, record.summary.id));
        return clientRecordOutcomeText(l10n, outcome);
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('client-note-body'),
          controller: fields['clientNoteBody'],
          fieldKey: 'clientNoteBody',
          label: l10n.clientRecordNoteBody,
          maxLines: 6,
          maxLength: ClientRecordLimits.noteBody,
        ),
        // a note keeps its category; only a sensitive record takes a sensitive note
        if (note == null && record.summary.category == ClientRecordCategory.sensitive)
          AppSwitchRow(
            key: const ValueKey('client-note-sensitive'),
            title: l10n.clientRecordNoteSensitive,
            value: sensitive,
            onChanged: (v) {
              sensitive = v;
              refresh();
            },
          ),
      ],
    );
  });
}

/// Records a decision of the customer [memberId] over the [consents] read; [byStaff] asks where it was given.
Future<void> showClientConsentSheet(
  BuildContext context,
  String workspaceId,
  String memberId, {
  required bool byStaff,
  required List<ClientConsent> consents,
}) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  var decision = ConsentDecision.given;
  return showScopedFormSheet(context, (ref) {
    final fields = FormControllers({'consentPurpose': '', 'consentDocument': '', 'consentEvidence': ''});
    ConsentDraft draft() => ConsentDraft(
      purpose: fields.text('consentPurpose'),
      documentVersion: fields.text('consentDocument'),
      decision: decision,
      evidence: byStaff ? fields.text('consentEvidence') : null,
    );
    return AppFormSheet(
      title: l10n.clientConsentRecord,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('client-consent-save'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in checkConsent(draft(), byStaff: byStaff, consents: consents))
          switch (p) {
            ConsentProblem.purpose => 'consentPurpose',
            ConsentProblem.documentVersion => 'consentDocument',
            ConsentProblem.evidence => 'consentEvidence',
            ConsentProblem.nothingToWithdraw => 'consentDecision',
          }: switch (p) {
            ConsentProblem.evidence => l10n.clientConsentEvidenceRequired,
            ConsentProblem.nothingToWithdraw => l10n.clientConsentNothingToWithdraw,
            _ => l10n.clientConsentTermsRequired,
          },
      },
      onSubmit: () async {
        final outcome = await ref.read(clientRecordCommandsProvider).recordConsent(
            workspaceId, memberId, draft(), byStaff: byStaff, consents: consents, attempt: attempt);
        ref.invalidate(clientConsentsOfProvider(workspaceId, memberId));
        return clientRecordOutcomeText(l10n, outcome);
      },
      builder: (context, refresh) => [
        AppTextField(key: const ValueKey('client-consent-purpose'), controller: fields['consentPurpose'],
            fieldKey: 'consentPurpose', label: l10n.clientRecordPurpose, maxLength: ClientRecordLimits.purpose),
        const FormGap(),
        AppTextField(key: const ValueKey('client-consent-document'), controller: fields['consentDocument'],
            fieldKey: 'consentDocument', label: l10n.clientConsentDocumentVersion,
            maxLength: ClientRecordLimits.documentVersion),
        const FormGap(),
        AppDropdownField<ConsentDecision>(
          key: const ValueKey('client-consent-decision'),
          fieldKey: 'consentDecision',
          label: l10n.exportColumnNameDecision,
          value: decision,
          items: [for (final d in ConsentDecision.values) if (d != ConsentDecision.unknown) (d, consentDecisionText(l10n, d))],
          onChanged: (d) {
            if (d != null) decision = d;
            refresh();
          },
        ),
        if (byStaff) ...[
          const FormGap(),
          AppTextField(key: const ValueKey('client-consent-evidence'), controller: fields['consentEvidence'],
              fieldKey: 'consentEvidence', label: l10n.clientConsentEvidence, maxLength: ClientRecordLimits.evidence),
        ],
      ],
    );
  });
}

/// The word of a decision.
String consentDecisionText(AppLocalizations l10n, ConsentDecision d) => switch (d) {
  ConsentDecision.given => l10n.clientConsentGiven,
  ConsentDecision.refused => l10n.clientConsentRefused,
  ConsentDecision.withdrawn => l10n.clientConsentWithdrawn,
  ConsentDecision.unknown => l10n.clientConsentUnknown,
};
