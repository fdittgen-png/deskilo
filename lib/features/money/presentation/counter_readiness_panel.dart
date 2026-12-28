// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5229 -- what the cashier acts on first; the specification, proof and confirmation in one collapsed section; the
// settings say they are the whole business's and leave out another country's. #5230 -- the declaration read as
// stored: one this app does not know is said so.
//
// #4184 (CS1) -- the counter's readiness as an owner reads it, and the counter's settings beside it: for the
// business's country and the case the owner declared, every operation with its outcome, the specification it rests
// on (version, in force since), the proof, and whether a tax professional confirmed it. An unavailable operation says
// why; a country the registry does not name says that nothing is supported. Nothing here is inferred: the outcome is
// the server's, the evidence its registry's. The settings are the registry editor's own (`counter.*`), so the
// declaration, the document channel and the customer rule are changed where every setting is.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/read_only_chip.dart';
import '../../../core/ui/loading_view.dart';
import '../../../l10n/app_localizations.dart';
import '../application/jurisdiction/installed_coverage.dart';
import '../domain/counter_till.dart';
import '../domain/till_adapter.dart';
import '../providers/till_providers.dart';
import 'till_commissioning_panel.dart';
import 'till_item_count.dart';
import 'till_nothing_to_sell.dart';
import 'till_text.dart';
import 'widgets/country_coverage_notice.dart';

/// The owner's declaration, in words; #5230: a value this app does not read is shown as stored, never as one it knows.
String _tillDeclarationText(AppLocalizations l10n, String declaration) => switch (FiscalObligation.fromWire(declaration)) {
  FiscalObligation.none => l10n.tillDeclarationNone,
  FiscalObligation.registerRequired => l10n.tillDeclarationRegister,
  null => l10n.tillDeclarationUnknown(declaration),
};

/// The readiness of [readiness]'s country, operation by operation. #5229: what a cashier acts on comes first (ready or
/// not, each operation's outcome and why one is unavailable); what each rests on and its proof are one collapsed
/// section below, still open to every reader.
class CounterReadinessPanel extends StatelessWidget {
  const CounterReadinessPanel({super.key, required this.readiness, required this.items, this.workspaceId});

  final TillReadiness readiness;

  /// How many items the till can sell; "Ready" is said only with at least one.
  final AsyncValue<int> items;

  /// The business whose items can be chosen here; null: the panel only tells.
  final String? workspaceId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final sells = readiness.sells;
    final count = items.value;
    final (summary, state) = switch (count) {
      _ when !sells => (l10n.tillReadinessBlocked, 'blocked'),
      null => (l10n.tillReadinessRulesMet, 'rules'),
      0 => (l10n.tillNoItemToSell, 'no-item'),
      _ => (l10n.tillReadinessSells, 'ready'),
    };
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.tillReadinessCase(readiness.country, _tillDeclarationText(l10n, readiness.fiscalObligation)),
          key: const ValueKey('counter-readiness-case'),
          style: theme.textTheme.titleSmall,
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            summary,
            key: ValueKey('counter-readiness-summary-$state'),
          ),
        ),
        _ItemCount(items: items, said: state == 'no-item'),
        if (count == 0)
          if (workspaceId case final workspace?)
            Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: TillItemDoors(workspaceId: workspace)),
        if (counterOperationOf(readiness.fiscalObligation) case final op?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: CoverageNotice(coverage: _coverage(readiness), operation: op),
          ),
        if (readiness.unknownCountry)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(l10n.tillReadinessUnknownCountry(readiness.country), key: const ValueKey('counter-readiness-no-row')),
          ),
        for (final o in readiness.operations) _Operation(operation: o),
        if (readiness.operations.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('counter-readiness-evidence'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(l10n.tillReadinessEvidenceTitle),
            children: [for (final o in readiness.operations) _Evidence(operation: o, format: format)],
          ),
        const FormGap(),
        Text(l10n.tillReadinessOffline, key: const ValueKey('counter-readiness-offline'), style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// The line that says how many items can be sold, that none can (unless [said] above it already), or that the items could
/// not be read. Nothing while they are read.
class _ItemCount extends StatelessWidget {
  const _ItemCount({required this.items, required this.said});

  final AsyncValue<int> items;
  final bool said;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = switch (items.value) {
      0 => said ? null : l10n.tillNoItemToSell,
      final n? => l10n.tillItemsCanBeSold(n),
      // #4414 kept: one line among others, the till behind it shows the failed read and its retry
      null => items.hasError ? l10n.tillReadinessItemsNotRead : null,
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(text, key: const ValueKey('counter-readiness-items')));
  }
}

/// The country coverage of the till's country, its counter cell read from this very answer: the same words the
/// setup and the VAT returns use, with nothing added to what the server said. The counter cell reads no tax
/// reference (only the catalogue, the installed modules and the registry rows), so none is waited for here: an
/// empty one keeps the panel drawable before the workspace context is ready.
CountryCoverage _coverage(TillReadiness readiness) =>
    installedCountryCoverage(readiness.country, const TaxReferenceSet([]), evidence: counterEvidenceOf(readiness));

class _Operation extends StatelessWidget {
  const _Operation({required this.operation});

  final TillOperation operation;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final o = operation;
    return Padding(
      key: ValueKey('counter-readiness-${o.operation}'),
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(tillOperationName(l10n, o), style: theme.textTheme.titleSmall),
              ReadOnlyChip(
                key: ValueKey('counter-readiness-${o.operation}-${o.supported ? 'supported' : 'unavailable'}'),
                avatar: Icon(o.supported ? Icons.check_circle_outline : Icons.block, size: 18),
                label: o.supported ? l10n.tillReadinessSupported : l10n.tillReadinessUnavailable,
              ),
            ],
          ),
          if (!o.supported &&
              TillUnavailableReason.fromWire(o.reason) == TillUnavailableReason.adapterMissing)
            Text(l10n.tillReadinessAdapterMissing),
          // #4371: the French journal is off: say where to turn it on; on, say what it is and that it is not certified
          if (!o.supported && TillUnavailableReason.fromWire(o.reason) == TillUnavailableReason.adapterOff)
            Text(l10n.tillJournalOff),
          if (o.supported && TillAdapter.fromWire(o.adapter) == TillAdapter.iscaFr)
            Text(l10n.tillReadinessNotCertified, key: ValueKey('counter-readiness-${o.operation}-not-certified')),
          if (!o.supported && o.note.isNotEmpty) Text(o.note),
        ],
      ),
    );
  }
}

/// #5229 -- what [operation] rests on, its proof, and whether a tax professional confirmed it: the technical detail.
class _Evidence extends StatelessWidget {
  const _Evidence({required this.operation, required this.format});

  final TillOperation operation;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final o = operation;
    final small = theme.textTheme.bodySmall;
    return Padding(
      key: ValueKey('counter-readiness-evidence-${o.operation}'),
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tillOperationName(l10n, o), style: theme.textTheme.labelLarge),
          if (o.specification.isNotEmpty)
            Text(
              l10n.tillReadinessSpecification(o.specification, o.specificationVersion, _day(o.effectiveFrom)),
              style: small,
            ),
          if (o.evidence.isNotEmpty) Text(l10n.tillReadinessEvidence(o.evidence), style: small),
          Text(o.confirmed ? l10n.tillReadinessConfirmed : l10n.tillReadinessUnconfirmed, style: small),
        ],
      ),
    );
  }

  String _day(String iso) => iso.isEmpty ? iso : format.isoDay(iso);
}

/// Opens the counter's readiness and settings over the till. Closing it reads the readiness again: the declaration
/// may have changed.
/// [keys] are the till's items as they are read again while the sheet is open.
Future<void> showCounterReadinessSheet(BuildContext context, {required String workspaceId, required ValueListenable<AsyncValue<List<TillKey>>> keys}) async {
  final container = ProviderScope.containerOf(context);
  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _ReadinessSheet(workspaceId: workspaceId, keys: keys),
  );
  container.invalidate(tillReadinessProvider(workspaceId));
}

class _ReadinessSheet extends ConsumerWidget {
  const _ReadinessSheet({required this.workspaceId, required this.keys});

  final String workspaceId;

  /// The till's items, read again while the sheet is open.
  final ValueListenable<AsyncValue<List<TillKey>>> keys;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: ListView(
        key: const ValueKey('counter-readiness-sheet'),
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.tillReadinessTitle, style: theme.textTheme.titleLarge),
          const FormGap(),
          ref
              .watch(tillReadinessProvider(workspaceId))
              .when(
                loading: () => const LoadingView(),
                error: (e, _) => ReadFailureBanner(
                  error: e,
                  onRetry: () => ref.invalidate(tillReadinessProvider(workspaceId)),
                  refusal: knownRefusalText(l10n, e),
                ),
                data: (readiness) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: keys,
                      builder: (context, keys, _) => Consumer(
                        builder: (context, ref, _) => CounterReadinessPanel(
                          readiness: readiness,
                          items: tillItemsToSell(ref, workspaceId: workspaceId, keys: keys, window: MediaQuery.sizeOf(context)),
                          workspaceId: workspaceId,
                        ),
                      ),
                    ),
                    const FormGap(),
                    TillCommissioningPanel(workspaceId: workspaceId, readiness: readiness),
                  ],
                ),
              ),
          const FormGap(),
          Text(l10n.tillReadinessSettings, style: theme.textTheme.titleMedium),
          // #5229 -- the settings are the business's, not one till's or one site's; another country's are not shown
          Text(l10n.tillReadinessSettingsScope, key: const ValueKey('counter-readiness-settings-scope'),
              style: theme.textTheme.bodySmall),
          ref.watch(counterSettingsEditorProvider)(
            workspaceId,
            counterSettingsNotFor(ref.watch(tillReadinessProvider(workspaceId)).value?.country),
          ),
        ],
      ),
    );
  }
}
