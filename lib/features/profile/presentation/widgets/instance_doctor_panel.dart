// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/instance/instance_bundle_asset.dart';
import '../../../../core/instance/instance_doctor.dart';
import '../../../../core/instance/instance_security_checks.dart' show heldInEnglish;
import '../../../../core/instance/management_api.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../l10n/app_localizations.dart';
import '../instance_failure_text.dart';
import 'instance_doctor_jobs_words.dart';

/// #1308 S3 — runs the doctor on a project and shows what it found:
/// *Protected* or *Attention required*, problems first, passed checks
/// folded away. Any alarm is reported through [onChecked] so the host can
/// hold its next step back; a warning is shown and does not block.
///
/// Built once, for the wizard's finish and for the Server screen's full
/// check (#1309). The token behind [api] lives in the host's state only.
class InstanceDoctorPanel extends ConsumerStatefulWidget {
  const InstanceDoctorPanel({
    super.key,
    required this.api,
    required this.projectRef,
    this.onChecked,
  });

  final SupabaseManagement api;
  final String projectRef;
  final ValueChanged<List<DoctorFinding>>? onChecked;

  @override
  ConsumerState<InstanceDoctorPanel> createState() =>
      _InstanceDoctorPanelState();
}

class _InstanceDoctorPanelState extends ConsumerState<InstanceDoctorPanel> {
  bool _running = false;
  List<DoctorFinding>? _findings;
  String? _error;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final findings = await ref.read(instanceDoctorRunnerProvider)(
          widget.api, widget.projectRef);
      if (!mounted) return;
      setState(() => _findings = findings);
      widget.onChecked?.call(findings);
    } on Object catch (e, st) {
      TraceLogger.instance
          .warn('instance', 'doctor could not run', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _error = e is ManagementApiException && e.unauthorized
            ? (context.l10n.instanceTokenRefused)
            : instanceFailureText(context.l10n, e));
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final filmed = ref.watch(recordingPrivacyProvider);
    final findings = filmed ? _findings?.map(filmedDoctorFinding).toList() : _findings;
    final problems = [
      ...?findings?.where((f) => f.level == DoctorLevel.alarm),
      ...?findings?.where((f) => f.level == DoctorLevel.warn),
    ];
    final passed = findings?.where((f) => !f.isProblem).toList() ?? const [];
    final alarm = problems.any((f) => f.level == DoctorLevel.alarm);
    return Card(
      key: const ValueKey('instance-doctor'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (findings != null)
              ListTile(
                key: ValueKey(alarm
                    ? 'instance-doctor-attention'
                    : 'instance-doctor-protected'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(alarm
                    ? Icons.gpp_maybe_outlined
                    : Icons.verified_user_outlined),
                title: Text(alarm
                    ? (l10n.instanceDoctorAttention)
                    : (l10n.instanceDoctorProtected)),
              ),
            for (final f in problems)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(f.level == DoctorLevel.alarm
                    ? Icons.error_outline
                    : Icons.warning_amber_outlined),
                title: Text(_title(l10n, f)),
                subtitle: Text(_detail(l10n, f, appFormatOf(context)).replaceAll(RegExp(r'\n\s+'), '\n')),
              ),
            if (passed.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(l10n.instanceDoctorPassed(passed.length)),
                children: [
                  for (final f in passed)
                    ListTile(
                      dense: true,
                      title: Text(_title(l10n, f)),
                      subtitle: Text(_detail(l10n, f, appFormatOf(context))),
                    ),
                ],
              ),
            if (findings != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  key: const ValueKey('instance-doctor-footer'),
                  problems.isEmpty
                      ? l10n.instanceDoctorAllHealthy
                      : l10n.instanceDoctorNeedsHuman(problems.length),
                ),
              ),
            if (_error case final error?)
              Text(error, style: TextStyle(color: theme.colorScheme.error)),
            if (_running) const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              key: const ValueKey('instance-doctor-run'),
              onPressed: _running ? null : _run,
              icon: const Icon(Icons.health_and_safety_outlined),
              label: Text(findings == null
                  ? (l10n.instanceDoctorRun)
                  : (l10n.invoiceIssueCheckAgain)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A probe's name in the member's language.
String _probe(AppLocalizations l10n, DoctorProbe probe) => switch (probe) {
  DoctorProbe.auth => l10n.instanceDoctorProbeAuth,
  DoctorProbe.signups => l10n.instanceDoctorProbeSignups,
  DoctorProbe.schema => l10n.instanceDoctorProbeSchema,
  DoctorProbe.security => l10n.instanceDoctorProbeSecurity,
  DoctorProbe.policies => l10n.instanceDoctorProbePolicies,
  DoctorProbe.grants => l10n.instanceDoctorProbeGrants,
  DoctorProbe.storage => l10n.instanceDoctorProbeStorage,
  DoctorProbe.hardening => l10n.instanceDoctorProbeHardening,
  DoctorProbe.roles => l10n.instanceDoctorProbeRoles,
  DoctorProbe.push => l10n.instanceDoctorProbePush,
  DoctorProbe.appUrl => l10n.instanceDoctorProbeAppUrl,
  DoctorProbe.factDelivery => l10n.instanceDoctorProbeFactDelivery,
  DoctorProbe.jobs => l10n.instanceDoctorProbeJobs,
  DoctorProbe.movedBack => l10n.instanceDoctorProbeMovedBack,
};

/// The title of a finding about the read and write rights.
String _grantsTitle(AppLocalizations l10n, GrantCheck check) => switch (check) {
  GrantCheck.skipped => l10n.instanceDoctorGrantsSkippedTitle,
  GrantCheck.unanswered => l10n.instanceDoctorGrantsUnansweredTitle,
  GrantCheck.match => l10n.instanceDoctorGrantsMatchTitle,
  GrantCheck.missing => l10n.instanceDoctorGrantsMissingTitle,
  GrantCheck.additional => l10n.instanceDoctorGrantsAdditionalTitle,
};

/// What such a finding says: [facts] is a [GrantCheck] and what it found.
String _grantsDetail(AppLocalizations l10n, List<Object> facts) =>
    switch (facts[0] as GrantCheck) {
      GrantCheck.skipped => l10n.instanceDoctorGrantsSkippedDetail,
      GrantCheck.unanswered => l10n.instanceDoctorGrantsUnansweredDetail,
      GrantCheck.match => l10n.instanceDoctorGrantsMatchDetail(facts[1] as int),
      GrantCheck.missing =>
        l10n.instanceDoctorGrantsMissingDetail('${facts[1]}'),
      GrantCheck.additional =>
        l10n.instanceDoctorGrantsAdditionalDetail('${facts[1]}'),
    };

/// What a finding about the app address of the functions says: it is missing,
/// or it names another app. [names] are the functions.
String _appUrlDetail(AppLocalizations l10n, DoctorWords words, String names) =>
    words == DoctorWords.appUrlMissing
    ? l10n.instanceDoctorAppUrlMissingDetail(names)
    : l10n.instanceDoctorAppUrlForeignDetail(names);

/// A finding's title in the member's language: the catalogue's wording where
/// the finding is typed, else the title as the doctor wrote it.
String _title(AppLocalizations l10n, DoctorFinding f) {
  final facts = f.facts;
  return switch (f.words) {
    null || DoctorWords.installationHeld => f.title,
    DoctorWords.stuckAccounts => l10n.instanceDoctorStuckTitle(f.count ?? 0),
    DoctorWords.probeFailed => l10n.instanceDoctorProbeFailedTitle(
      _probe(l10n, facts[0] as DoctorProbe),
    ),
    DoctorWords.signupsNobodyConfirmed => l10n.instanceDoctorSignupsNobodyTitle,
    DoctorWords.schemaNoVersion => l10n.instanceDoctorSchemaNoVersionTitle,
    DoctorWords.policyDriftSkipped =>
      l10n.instanceDoctorPolicyDriftSkippedTitle,
    DoctorWords.policiesMatch => l10n.instanceDoctorPoliciesMatchTitle,
    DoctorWords.grants => _grantsTitle(l10n, f.facts[0] as GrantCheck),
    DoctorWords.storageScoped => l10n.instanceDoctorStorageScopedTitle,
    DoctorWords.guardRealtime => l10n.instanceDoctorGuardRealtimeTitle,
    DoctorWords.guardDefiner => l10n.instanceDoctorGuardDefinerTitle,
    DoctorWords.guardAnonView => l10n.instanceDoctorGuardAnonViewTitle,
    DoctorWords.guardSecretGrants => l10n.instanceDoctorGuardSecretGrantsTitle,
    DoctorWords.guardPublicBucket => l10n.instanceDoctorGuardPublicBucketTitle,
    DoctorWords.rolesUndeclared || DoctorWords.rolesUnknown => _rolesTitle(l10n, f.words!),
    DoctorWords.jobs || DoctorWords.movedBack => doctorDatabaseTitle(l10n, f),
    DoctorWords.factBacklog ||
    DoctorWords.pushOwn ||
    DoctorWords.pushForeign => _hostTitle(l10n, f.words!),
    DoctorWords.appUrlMissing ||
    DoctorWords.appUrlForeign => _appUrlTitle(l10n, f.words!),
    DoctorWords.authBaseline => l10n.instanceDoctorAuthBaselineTitle,
    DoctorWords.authCodesLong => l10n.instanceDoctorAuthCodesLongTitle,
    DoctorWords.authPasswordShort =>
      l10n.instanceDoctorAuthPasswordShortTitle(facts[2] as int),
    DoctorWords.authReauthOff => l10n.instanceDoctorAuthReauthOffTitle,
  };
}

/// The title of a finding about the roles of the installation: not declared, or one this app does not know.
String _rolesTitle(AppLocalizations l10n, DoctorWords words) => words == DoctorWords.rolesUnknown
    ? l10n.instanceDoctorRolesUnknownTitle
    : l10n.instanceDoctorRolesUndeclaredTitle;

/// What such a finding says, from its [facts].
String _rolesDetail(AppLocalizations l10n, DoctorWords words, List<Object> facts) => words == DoctorWords.rolesUnknown
    ? l10n.instanceDoctorRolesUnknownDetail('${facts[0]}')
    : l10n.instanceDoctorRolesUndeclaredDetail(l10n.instanceDoctorHeld(facts[0] as int, facts[1] as int));

/// The title of a finding about what this host sends: its push calls, its membership facts.
String _hostTitle(AppLocalizations l10n, DoctorWords words) => switch (words) {
  DoctorWords.factBacklog => l10n.instanceDoctorFactBacklogTitle,
  DoctorWords.pushForeign => l10n.instanceDoctorPushForeignTitle,
  _ => l10n.instanceDoctorPushOwnTitle,
};

/// #3916 -- the title of a finding about the app address of the functions.
String _appUrlTitle(AppLocalizations l10n, DoctorWords words) =>
    words == DoctorWords.appUrlMissing
    ? l10n.instanceDoctorAppUrlMissingTitle
    : l10n.instanceDoctorAppUrlForeignTitle;

/// A finding's detail in the member's language. The held phrase of an
/// installation is worded from `instanceDoctorHeld`; the sentences the doctor
/// still writes itself stay as it wrote them. [format] writes a time as the reader does.
String _detail(AppLocalizations l10n, DoctorFinding f, AppFormat format) {
  final facts = f.facts;
  return switch (f.words) {
    null || DoctorWords.stuckAccounts => f.detail,
    DoctorWords.installationHeld when facts.length == 2 => f.detail.replaceFirst(
      heldInEnglish(facts[0] as int, facts[1] as int),
      l10n.instanceDoctorHeld(facts[0] as int, facts[1] as int),
    ),
    DoctorWords.installationHeld => f.detail,
    DoctorWords.probeFailed => l10n.instanceDoctorProbeFailedDetail(
      facts[1] as int,
      '${facts[2]}',
    ),
    DoctorWords.signupsNobodyConfirmed =>
      l10n.instanceDoctorSignupsNobodyDetail(facts[0] as int),
    DoctorWords.schemaNoVersion => l10n.instanceDoctorSchemaNoVersionDetail(
      facts[0] as int,
      facts[1] as int,
    ),
    DoctorWords.policyDriftSkipped =>
      l10n.instanceDoctorPolicyDriftSkippedDetail,
    DoctorWords.policiesMatch =>
      l10n.instanceDoctorPoliciesMatchDetail(facts[0] as int),
    DoctorWords.grants => _grantsDetail(l10n, facts),
    DoctorWords.storageScoped =>
      l10n.instanceDoctorStorageScopedDetail(facts[0] as int),
    DoctorWords.guardRealtime =>
      l10n.instanceDoctorGuardRealtimeDetail('${facts[0]}'),
    DoctorWords.guardDefiner =>
      l10n.instanceDoctorGuardDefinerDetail('${facts[0]}'),
    DoctorWords.guardAnonView =>
      l10n.instanceDoctorGuardAnonViewDetail('${facts[0]}'),
    DoctorWords.guardSecretGrants =>
      l10n.instanceDoctorGuardSecretGrantsDetail('${facts[0]}'),
    DoctorWords.guardPublicBucket =>
      l10n.instanceDoctorGuardPublicBucketDetail('${facts[0]}'),
    DoctorWords.rolesUndeclared || DoctorWords.rolesUnknown => _rolesDetail(l10n, f.words!, facts),
    DoctorWords.factBacklog => l10n.instanceDoctorFactBacklogDetail('${facts[0]}', facts[1] as int, facts[2] as int, '${facts[3]}'),
    DoctorWords.jobs || DoctorWords.movedBack => doctorDatabaseDetail(l10n, f, format),
    DoctorWords.pushOwn => l10n.instanceDoctorPushOwnDetail('${facts[0]}'),
    DoctorWords.pushForeign =>
      l10n.instanceDoctorPushForeignDetail('${facts[0]}'),
    DoctorWords.appUrlMissing || DoctorWords.appUrlForeign =>
      _appUrlDetail(l10n, f.words!, '${facts[0]}'),
    DoctorWords.authBaseline =>
      l10n.instanceDoctorAuthBaselineDetail(facts[0] as int),
    DoctorWords.authCodesLong ||
    DoctorWords.authPasswordShort ||
    DoctorWords.authReauthOff =>
      l10n.instanceDoctorAuthFixDetail('${facts[0]}', '${facts[1]}'),
  };
}
