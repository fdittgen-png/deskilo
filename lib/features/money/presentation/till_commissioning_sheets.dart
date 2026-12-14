// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the owner's three commissioning forms: a piece of evidence (of the business or of a till, naming the app
// release where the country's evidence covers a release), an exemption (its basis and its expiry, both required), and
// the reasoned reopening of selling past a German TSE outage's cutoff. The rules are the domain's; the server decides.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/till_commissioning.dart';
import 'till_text.dart';

/// The name of an evidence [kind] (or of the TSE's connection and client).
String tillEvidenceKindName(AppLocalizations l10n, TillEvidence kind) =>
    switch (kind) {
      TillEvidence.releaseCertificate => l10n.tillEvidenceReleaseCertificate,
      TillEvidence.installation => l10n.tillEvidenceInstallation,
      TillEvidence.tseCertification => l10n.tillEvidenceTseCertification,
      TillEvidence.clientRegistration => l10n.tillEvidenceClientRegistration,
      TillEvidence.tseConnection => l10n.tillEvidenceTseConnection,
      TillEvidence.tseClient => l10n.tillEvidenceTseClient,
      TillEvidence.unknown => l10n.tillEvidenceOther,
    };

/// Why a piece is missing, in words.
String tillCommissioningReasonText(
  AppLocalizations l10n,
  TillCommissioningReason reason,
) => switch (reason) {
  TillCommissioningReason.missing => l10n.tillGapMissing,
  TillCommissioningReason.expired => l10n.tillGapExpired,
  TillCommissioningReason.siteChanged => l10n.tillGapSiteChanged,
  TillCommissioningReason.releaseChanged => l10n.tillGapReleaseChanged,
  TillCommissioningReason.tseReplaced => l10n.tillGapTseReplaced,
  TillCommissioningReason.tseDisconnected => l10n.tillGapTseDisconnected,
  TillCommissioningReason.tseTest => l10n.tillGapTseTest,
  TillCommissioningReason.tseClientMissing => l10n.tillGapTseClientMissing,
  TillCommissioningReason.unknown => l10n.tillGapUnknown,
};

/// The evidence form over [kinds]; [tills] by id and name for a till's evidence, [release] the app's own. True once
/// recorded.
Future<bool> showTillEvidenceSheet(
  BuildContext context, {
  required List<TillEvidenceKind> kinds,
  required List<(String, String)> tills,
  required String release,
  required Future<void> Function(
    TillEvidenceKind kind,
    String? tillId,
    String reference,
    String release,
    DateTime? validUntil,
  )
  record,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({
    TillCommissioningField.release.name: release,
  });
  TillEvidenceKind? kind = kinds.length == 1 ? kinds.single : null;
  String? tillId;
  DateTime? validUntil;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillCommissioningRecord,
      submitLabel: l10n.tillCommissioningRecord,
      submitKey: const ValueKey('till-evidence-submit'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in tillEvidenceProblems(
          kind: kind,
          tillId: tillId,
          reference: fields[TillCommissioningField.reference.name].text,
          release: fields[TillCommissioningField.release.name].text,
        ))
          p.name: switch (p) {
            TillCommissioningField.kind => l10n.tillCommissioningKindMissing,
            TillCommissioningField.till => l10n.tillCommissioningTillMissing,
            TillCommissioningField.release =>
              l10n.tillCommissioningReleaseMissing,
            _ => l10n.tillCommissioningReferenceMissing,
          },
      },
      onSubmit: () async {
        try {
          final k = kind!;
          await record(
            k,
            k.forTill ? tillId : null,
            fields[TillCommissioningField.reference.name].text.trim(),
            k.namesRelease
                ? fields[TillCommissioningField.release.name].text.trim()
                : '',
            validUntil,
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'the commissioning evidence was not recorded',
            error: e,
            stackTrace: st,
          );
          return tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppDropdownField<TillEvidenceKind>(
          key: const ValueKey('till-evidence-kind'),
          fieldKey: TillCommissioningField.kind.name,
          label: l10n.tillCommissioningKind,
          value: kind,
          items: [
            for (final k in kinds) (k, tillEvidenceKindName(l10n, k.evidence)),
          ],
          itemKey: (k) => ValueKey('till-evidence-kind-${k.kind}'),
          onChanged: (k) {
            kind = k;
            refresh();
          },
        ),
        if (kind?.forTill ?? false) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('till-evidence-till'),
            fieldKey: TillCommissioningField.till.name,
            label: l10n.tillTitle,
            value: tillId,
            items: tills,
            onChanged: (t) => tillId = t,
          ),
        ],
        const FormGap(),
        AppTextField(
          key: const ValueKey('till-evidence-reference'),
          controller: fields[TillCommissioningField.reference.name],
          fieldKey: TillCommissioningField.reference.name,
          label: l10n.tillCommissioningReference,
        ),
        if (kind?.namesRelease ?? false) ...[
          const FormGap(),
          AppTextField(
            key: const ValueKey('till-evidence-release'),
            controller: fields[TillCommissioningField.release.name],
            fieldKey: TillCommissioningField.release.name,
            label: l10n.tillCommissioningRelease,
          ),
        ],
        const FormGap(),
        AppDateField(
          key: const ValueKey('till-evidence-valid-until'),
          label: l10n.tillCommissioningValidUntil,
          value: validUntil,
          onChanged: (read) => validUntil = read.date,
        ),
      ],
    ),
  );
}

/// The exemption form; [today] is the business's day. True once granted.
Future<bool> showTillExemptionSheet(
  BuildContext context, {
  required DateTime today,
  required Future<void> Function(String basis, DateTime expiresAt) grant,
}) {
  final l10n = context.l10n;
  final fields = FormControllers();
  DateTime? expiresOn;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillExemptionGrant,
      submitLabel: l10n.tillExemptionGrant,
      submitKey: const ValueKey('till-exemption-submit'),
      onDispose: fields.dispose,
      validate: () => {
        for (final p in tillExemptionProblems(
          basis: fields[TillCommissioningField.basis.name].text,
          expiresOn: expiresOn,
          today: today,
        ))
          p.name: p == TillCommissioningField.basis
              ? l10n.tillExemptionBasisMissing
              : l10n.tillExemptionExpiryMissing,
      },
      onSubmit: () async {
        try {
          final day = expiresOn!;
          // the exemption runs to the end of the day the owner chose
          await grant(
            fields[TillCommissioningField.basis.name].text.trim(),
            DateTime(day.year, day.month, day.day + 1),
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'the exemption was not granted',
            error: e,
            stackTrace: st,
          );
          return tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('till-exemption-basis'),
          controller: fields[TillCommissioningField.basis.name],
          fieldKey: TillCommissioningField.basis.name,
          label: l10n.tillExemptionBasis,
          maxLines: 3,
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('till-exemption-expiry'),
          fieldKey: TillCommissioningField.expiry.name,
          label: l10n.tillExemptionExpiry,
          value: expiresOn,
          isRequired: true,
          onChanged: (read) => expiresOn = read.date,
        ),
      ],
    ),
  );
}

/// The reasoned reopening of selling past a TSE outage's cutoff. True once recorded.
Future<bool> showTillReopenSheet(
  BuildContext context, {
  required Future<void> Function(String reason) reopen,
}) {
  final l10n = context.l10n;
  final fields = FormControllers();
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillOutageReopen,
      submitLabel: l10n.tillOutageReopen,
      submitKey: const ValueKey('till-reopen-submit'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields[TillCommissioningField.reason.name].text.trim().isEmpty)
          TillCommissioningField.reason.name:
              l10n.tillOutageReopenReasonMissing,
      },
      onSubmit: () async {
        try {
          await reopen(fields[TillCommissioningField.reason.name].text.trim());
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'selling was not reopened',
            error: e,
            stackTrace: st,
          );
          return tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('till-reopen-reason'),
          controller: fields[TillCommissioningField.reason.name],
          fieldKey: TillCommissioningField.reason.name,
          label: l10n.tillOutageReopenReason,
          maxLines: 3,
        ),
      ],
    ),
  );
}

/// The commissioning mode: warn only, or enforce (the server refuses enforce while evidence is missing). True once
/// switched.
Future<bool> showTillModeSheet(
  BuildContext context, {
  required TillCommissioningMode current,
  required Future<void> Function(TillCommissioningMode mode) setMode,
}) {
  final l10n = context.l10n;
  var mode = current == TillCommissioningMode.unknown
      ? TillCommissioningMode.warn
      : current;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.tillCommissioningModeSwitch,
      submitLabel: l10n.tillCommissioningModeSwitch,
      submitKey: const ValueKey('till-mode-submit'),
      onSubmit: () async {
        try {
          await setMode(mode);
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'the commissioning mode was not switched',
            error: e,
            stackTrace: st,
          );
          return tillProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppDropdownField<TillCommissioningMode>(
          key: const ValueKey('till-mode-field'),
          label: l10n.tillCommissioningModeField,
          value: mode,
          items: [
            (
              TillCommissioningMode.warn,
              l10n.settingChoiceCounterCommissioningModeWarn,
            ),
            (
              TillCommissioningMode.enforce,
              l10n.settingChoiceCounterCommissioningModeEnforce,
            ),
          ],
          itemKey: (m) => ValueKey('till-mode-${m.wire}'),
          helper: l10n.settingHintCounterCommissioningMode,
          onChanged: (m) => mode = m ?? mode,
        ),
      ],
    ),
  );
}
