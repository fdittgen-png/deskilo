// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "prices and plans": the preset levels members may choose,
// offered through the billing screen's own write
// ([OfferSubscriptionLevels]), beside the fee bands, day packages and
// carnets that price them, as stored; those are edited in Billing, one tap
// away. The preview is what a member pays at each offered level, found
// the way the agreement letter finds it ([memberPriceList]), and follows
// the chips before anything is saved. Levels picked and not offered are
// kept as the step's draft on the server (#2869), through the frame the
// guide hands in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/setup_draft_form.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/offer_subscription_levels.dart';
import '../../domain/credit_product.dart';
import '../../domain/fee_band.dart';
import '../../domain/member_price_list.dart' show includedHalfDays;
import '../../domain/package.dart';
import '../../domain/subscription_levels.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';
import 'billing_one_fee.dart';
import 'setup_one_fee_step.dart';
import 'setup_price_list.dart';

/// The step "prices": the levels a business with places offers, or the one fee of a business without.
class SetupPricingStep extends ConsumerWidget {
  const SetupPricingStep({
    super.key,
    required this.workspaceId,
    required this.currencyCode,
    required this.carnetsOn,
    required this.hasPlaces,
    required this.draft,
  });

  final String workspaceId;
  final String currencyCode;

  /// Whether the business has bookable places (#3547): the step's words are
  /// about a place, a membership and a day only then.
  final bool hasPlaces;

  /// Whether the workspace sells carnets: off, none is read or listed.
  final bool carnetsOn;

  /// Keeps the levels picked and not offered as the step's draft.
  final SetupDraftFrameBuilder draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bands = ref.watch(feeBandsProvider);
    // whether one amount is all to ask is known from the fees alone, so nothing else is read before
    if (!hasPlaces && bands.isLoading && !bands.hasValue) return const LoadingView();
    if (bands.value case final stored? when BillingOneFee.asked(places: hasPlaces, bands: stored)) {
      return SetupOneFeeStep(
        workspaceId: workspaceId,
        currencyCode: currencyCode,
        stored: stored.firstOrNull,
        draft: draft,
      );
    }
    final levels = ref.watch(subscriptionLevelsProvider);
    final packages = ref.watch(allPackagesProvider);
    final carnets = carnetsOn
        ? ref.watch(creditProductsProvider)
        : const AsyncData(<CreditProduct>[]);
    final all = [bands, levels, packages, carnets];
    // #4414 kept: the first failed read, shown with ReadFailureBanner below
    final failed = all.where((v) => v.hasError && !v.hasValue).firstOrNull;
    if (failed != null) {
      return Padding(
        padding: AppSpacing.lgAll,
        child: ReadFailureBanner(
          key: const ValueKey('setup-pricing-failed'),
          error: failed.error!,
          onRetry: () => ref
            ..invalidate(feeBandsProvider)
            ..invalidate(subscriptionLevelsProvider)
            ..invalidate(allPackagesProvider)
            ..invalidate(creditProductsProvider),
        ),
      );
    }
    if (all.any((v) => !v.hasValue)) return const LoadingView();
    // #3283 — what a level buys, on this workspace's own month.
    final days = ref.watch(monthOpenDaysProvider);
    // #4414 kept: the example says a failed month itself
    final basis = (openDays: days.value, failed: days.hasError && !days.hasValue); // empty-ok: an unread month shows no example, a failed one says so
    return _PricingPage(
      basis: basis,
      draft: draft,
      workspaceId: workspaceId,
      currencyCode: currencyCode,
      hasPlaces: hasPlaces,
      stored: levels.requireValue,
      bands: bands.requireValue,
      packages: [
        for (final p in packages.requireValue)
          if (p.active) p,
      ],
      carnets: carnetsOn
          ? [
              for (final c in carnets.requireValue)
                if (c.active) c,
            ]
          : null,
    );
  }
}

class _PricingPage extends ConsumerStatefulWidget {
  const _PricingPage({
    required this.basis,
    required this.draft,
    required this.workspaceId,
    required this.currencyCode,
    required this.hasPlaces,
    required this.stored,
    required this.bands,
    required this.packages,
    required this.carnets,
  });

  final String workspaceId;
  final String currencyCode;
  final bool hasPlaces;
  final SubscriptionLevels stored;
  final List<FeeBand> bands;

  /// #3283 — this month's open days, null while unread; failed when unread.
  final ({int? openDays, bool failed}) basis;
  final List<Package> packages;

  /// Null while carnets are off.
  final List<CreditProduct>? carnets;
  final SetupDraftFrameBuilder draft;

  @override
  ConsumerState<_PricingPage> createState() => _PricingPageState();
}

class _PricingPageState extends ConsumerState<_PricingPage> {
  late final _presets = ValueNotifier<Set<int>>({
    ...widget.stored.enabledPresets,
  });
  final _busy = ValueNotifier<bool>(false);

  late final _kept = SetupDraftForm(
    edits: _presets,
    answers: () => {
      'presets': [..._presets.value]..sort(),
    },
    fill: (answers) => _presets.value = switch (answers?['presets']) {
      final List<Object?> picked => {...picked.whereType<int>()},
      _ => {...widget.stored.enabledPresets},
    },
  );

  @override
  void dispose() {
    _presets.dispose();
    _busy.dispose();
    super.dispose();
  }

  void _toggle(int preset, {required bool on}) => _presets.value = {
    for (final p in _presets.value)
      if (p != preset) p,
    if (on) preset,
  };

  Future<void> _offer() async {
    final l10n = context.l10n;
    _busy.value = true;
    final saves = SavedTables(ref, const ['workspaces']);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'setup pricing levels failed',
      errorText: l10n.setupPricingSaveFailed,
      action: () => ref
          .read(offerSubscriptionLevelsProvider)
          .offer(widget.workspaceId, widget.stored, _presets.value),
    );
    // The page reads the stored levels again whether or not it landed.
    unawaited(saves.refresh());
    if (!mounted) return;
    _busy.value = false;
    if (!ok) return;
    AppSnack.success(context, l10n.billingSaved);
    await _kept.applied();
  }

  @override
  Widget build(BuildContext context) {
    final money = appFormatOf(context).moneyIn(widget.currencyCode);
    return SetupStepLayout(
      form: widget.draft(
        form: _kept,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.l10n.setupStepHintFor(
                'pricing',
                hasPlaces: widget.hasPlaces,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            ListenableBuilder(
              listenable: Listenable.merge([_presets, _busy]),
              builder: (context, _) => _LevelsPreset(
                basis: widget.basis,
                presets: _presets.value,
                busy: _busy.value,
                onToggle: _toggle,
                onOffer: _offer,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _Catalogue(
              bands: widget.bands,
              packages: widget.packages,
              carnets: widget.carnets,
              money: money.formatMinor,
            ),
          ],
        ),
      ),
      preview: ValueListenableBuilder<Set<int>>(
        valueListenable: _presets,
        builder: (context, presets, _) => SetupPriceList(
          levels: {...presets, ...widget.stored.extraLevels},
          bands: widget.bands,
          money: money.formatMinor,
        ),
      ),
    );
  }
}

class _LevelsPreset extends StatelessWidget {
  const _LevelsPreset({
    required this.basis,
    required this.presets,
    required this.busy,
    required this.onToggle,
    required this.onOffer,
  });

  final ({int? openDays, bool failed}) basis;
  final Set<int> presets;
  final bool busy;
  final void Function(int preset, {required bool on}) onToggle;
  final VoidCallback onOffer;

  /// #3283 — a level explained with this month's own open days, never a
  /// universal rule; unread days say so instead of inventing an example.
  List<Widget> _basis(AppLocalizations l10n, AppFormat format) => switch (basis) {
    (openDays: final days?, failed: _) => [
      Text(
        l10n.setupPricingLevelsBasis(days),
        key: const ValueKey('setup-pricing-basis'),
      ),
      for (final pct in SubscriptionLevels.presets)
        Text(
          l10n.setupPricingLevelIncludes(
            format.ratePercent(pct),
            includedHalfDays(days, pct),
          ),
          key: ValueKey('setup-pricing-includes-$pct'),
        ),
      const SizedBox(height: AppSpacing.sm),
    ],
    (openDays: null, failed: true) => [
      Text(
        l10n.setupPricingLevelsBasisUnknown,
        key: const ValueKey('setup-pricing-basis-unknown'),
      ),
      const SizedBox(height: AppSpacing.sm),
    ],
    _ => const [],
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.billingLevels,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.setupPricingLevelsBody),
        const SizedBox(height: AppSpacing.sm),
        ..._basis(l10n, appFormatOf(context)),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final preset in SubscriptionLevels.presets)
              FilterChip(
                key: ValueKey('setup-pricing-level-$preset'),
                label: Text(appFormatOf(context).ratePercent(preset)),
                selected: presets.contains(preset),
                onSelected: busy ? null : (on) => onToggle(preset, on: on),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          key: const ValueKey('setup-pricing-offer'),
          onPressed: busy ? null : onOffer,
          child: Text(l10n.setupPricingOffer),
        ),
      ],
    );
  }
}

/// The bands, packages and carnets as stored, and the way to Billing.
class _Catalogue extends StatelessWidget {
  const _Catalogue({
    required this.bands,
    required this.packages,
    required this.carnets,
    required this.money,
  });

  final List<FeeBand> bands;
  final List<Package> packages;
  final List<CreditProduct>? carnets;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = Theme.of(context).textTheme.titleMedium;
    final carnets = this.carnets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.billingFeeBands, style: title),
        if (bands.isEmpty)
          Text(
            l10n.setupPricingNoBands,
            key: const ValueKey('setup-pricing-no-bands'),
          ),
        for (final b in bands)
          _Line(
            key: ValueKey('setup-pricing-band-${b.toPct}'),
            text: l10n.setupPricingBand(
              appFormatOf(context).ratePercent(b.fromPct),
              appFormatOf(context).ratePercent(b.toPct),
              money(b.feeCents),
              money(b.overageFeeCents),
            ),
          ),
        if (packages.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(l10n.billingPackages, style: title),
          for (final p in packages)
            _Line(
              key: ValueKey('setup-pricing-package-${p.id}'),
              text: p.name,
              detail: l10n.billingPackageSummary(p.days, money(p.priceCents)),
            ),
        ],
        if (carnets != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(l10n.carnetsTitle, style: title),
          if (carnets.isEmpty) Text(l10n.carnetsEmpty),
          for (final c in carnets)
            _Line(
              key: ValueKey('setup-pricing-carnet-${c.id}'),
              text: c.name,
              detail: l10n.carnetSummary(c.halfDays, money(c.priceCents)),
            ),
        ],
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          key: const ValueKey('setup-pricing-open-billing'),
          onPressed: () => context.push(Routes.billing),
          child: Text(l10n.setupPricingOpenBilling),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({super.key, required this.text, this.detail});
  final String text;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(text),
      subtitle: detail == null ? null : Text(detail),
    );
  }
}
