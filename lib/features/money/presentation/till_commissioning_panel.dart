// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the till's commissioning as the readiness tells it: commissioned, exempt until a date, not commissioned
// with what is missing (for the business and for each till), or not required; and Germany's open TSE outages, with
// when new sales stop. The owner records evidence, grants an exemption and reopens selling after the cutoff here; a
// cashier reads the state and the dates only (the server leaves the details out for them).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart' show appVersionProvider;
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart';
import '../providers/till_drawer_providers.dart';
import '../providers/till_providers.dart';
import 'till_commissioning_sheets.dart';

/// The commissioning section of [readiness] for the business [workspaceId].
class TillCommissioningPanel extends ConsumerWidget {
  const TillCommissioningPanel({
    super.key,
    required this.workspaceId,
    required this.readiness,
  });

  final String workspaceId;
  final TillReadiness readiness;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = appFormatOf(context);
    final c = readiness.commissioning;
    final names = {for (final t in readiness.tills) t.tillId: t.name};
    final owner = readiness.owner;
    return Column(
      key: const ValueKey('till-commissioning'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.tillCommissioningTitle, style: theme.textTheme.titleMedium),
        const FormGap.small(),
        Text(
          _stateText(l10n, format, c),
          key: ValueKey(
            'till-commissioning-state-${c.state.wire.isEmpty ? 'unknown' : c.state.wire}',
          ),
        ),
        if (c.exemptionBasis.isNotEmpty)
          Text(
            l10n.tillCommissioningBasis(c.exemptionBasis),
            style: theme.textTheme.bodySmall,
          ),
        if (c.exemptionLapsedAt case final lapsed?
            when c.state != TillCommissioningState.exempt)
          Text(
            l10n.tillCommissioningLapsed(format.date(lapsed)),
            key: const ValueKey('till-commissioning-lapsed'),
          ),
        for (final g in c.missing.where((g) => g.scope != 'till'))
          _gap(l10n, g),
        for (final t in readiness.tills.where((t) => t.missing.isNotEmpty)) ...[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(t.name, style: theme.textTheme.titleSmall),
          ),
          for (final g in t.missing) _gap(l10n, g, till: t.tillId),
        ],
        for (final o in readiness.outages)
          Padding(
            key: ValueKey('till-outage-${o.outageId}'),
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (o.blocked ? l10n.tillOutageBlocked : l10n.tillOutageOpen)(
                    names[o.tillId] ?? '',
                    format.dateTime(o.startedAt),
                    format.dateTime(o.cutoffAt),
                  ),
                ),
                if (o.reopenedUntil case final until?)
                  Text(l10n.tillOutageReopened(format.dateTime(until))),
                if (owner && o.blocked)
                  TextButton(
                    key: ValueKey('till-outage-reopen-${o.outageId}'),
                    onPressed: () =>
                        unawaited(_reopen(context, ref, o.outageId)),
                    child: Text(l10n.tillOutageReopen),
                  ),
              ],
            ),
          ),
        if (owner && c.state != TillCommissioningState.notRequired) ...[
          const FormGap(),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (c.kinds.isNotEmpty)
                OutlinedButton(
                  key: const ValueKey('till-commissioning-record'),
                  onPressed: () => unawaited(_record(context, ref)),
                  child: Text(l10n.tillCommissioningRecord),
                ),
              OutlinedButton(
                key: const ValueKey('till-commissioning-exempt'),
                onPressed: () => unawaited(_exempt(context, ref)),
                child: Text(l10n.tillExemptionGrant),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _gap(AppLocalizations l10n, TillCommissioningGap g, {String? till}) =>
      Text(
        l10n.tillCommissioningGap(
          tillEvidenceKindName(l10n, g.kind),
          tillCommissioningReasonText(l10n, g.reason),
        ),
        key: ValueKey('till-commissioning-gap-${till ?? 'business'}-${g.kind}'),
      );

  static String _stateText(
    AppLocalizations l10n,
    AppFormat format,
    TillCommissioning c,
  ) => switch (c.state) {
    TillCommissioningState.commissioned => l10n.tillCommissioningCommissioned,
    TillCommissioningState.exempt => l10n.tillCommissioningExempt(
      c.exemptUntil == null ? '' : format.date(c.exemptUntil!),
    ),
    TillCommissioningState.notRequired => l10n.tillCommissioningNotRequired,
    TillCommissioningState.notCommissioned ||
    TillCommissioningState.unknown => l10n.tillCommissioningNotCommissioned,
  };

  void _changed(WidgetRef ref, bool done) {
    if (done) ref.invalidate(tillReadinessProvider(workspaceId));
  }

  Future<void> _record(BuildContext context, WidgetRef ref) async {
    final port = ref.read(tillCommissioningPortProvider);
    final done = await showTillEvidenceSheet(
      context,
      kinds: readiness.commissioning.kinds,
      tills: [for (final t in readiness.tills) (t.tillId, t.name)],
      release: ref.read(appVersionProvider).value ?? '',
      record: (kind, tillId, reference, release, validUntil) =>
          port.recordEvidence(
            workspaceId,
            kind: kind.kind,
            reference: reference,
            tillId: tillId,
            release: release.isEmpty ? null : release,
            validUntil: validUntil,
          ),
    );
    _changed(ref, done);
  }

  Future<void> _exempt(BuildContext context, WidgetRef ref) async {
    final port = ref.read(tillCommissioningPortProvider);
    final now = ref.read(clockProvider).now();
    final done = await showTillExemptionSheet(
      context,
      today: DateTime(now.year, now.month, now.day),
      grant: (basis, expiresAt) =>
          port.grantExemption(workspaceId, basis: basis, expiresAt: expiresAt),
    );
    _changed(ref, done);
  }

  Future<void> _reopen(
    BuildContext context,
    WidgetRef ref,
    String outageId,
  ) async {
    final port = ref.read(tillCommissioningPortProvider);
    final done = await showTillReopenSheet(
      context,
      reopen: (reason) =>
          port.reopenOutage(workspaceId, outageId: outageId, reason: reason),
    );
    _changed(ref, done);
  }
}
