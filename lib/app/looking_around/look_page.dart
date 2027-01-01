// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `/look`: the made-up businesses this server shows to anybody. For each scenario its story and its businesses, each with a way in
// through the owner's eyes and through a member's. No account is asked for and none is used: whoever is signed in looks as nobody too.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/demo/demo_loader.dart' show loadLookLibrary;
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/looking_around/data/look_scenario.dart';
import '../../core/looking_around/look_providers.dart';
import '../../core/looking_around/look_tab.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/refusal_text.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/kit_card.dart';
import '../../core/ui/kit/page_back_button.dart';
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/kit/progress_mark.dart';

/// The width a card of a business wants at least; beside each other where there is room.
const _cardWidth = 320.0;

class LookPage extends ConsumerStatefulWidget {
  const LookPage({super.key});

  static const retryKey = Key('look-retry');
  static Key inKey(String businessId, LookSight sight) => Key('look-in-$businessId-${sight.name}');

  @override
  ConsumerState<LookPage> createState() => _LookPageState();
}

class _LookPageState extends ConsumerState<LookPage> {
  /// The way in that was pressed, while the visit begins.
  Key? _entering;

  /// Why the visit last asked for did not begin, said at the business it was asked for.
  ({String business, String why})? _refused;

  @override
  void initState() {
    super.initState();
    // Out of search engines until the operator's setting is read, and for good where it says so.
    keepOutOfSearch(out: true);
  }

  @override
  void dispose() {
    keepOutOfSearch(out: false);
    super.dispose();
  }

  Future<void> _enter(LookScenario scenario, LookBusiness business, LookSight sight) async {
    if (_entering != null) return;
    setState(() {
      _entering = LookPage.inKey(business.id, sight);
      _refused = null;
    });
    try {
      await loadLookLibrary();
      await ref.read(lookVisitProvider.notifier).enter(scenario, business, sight);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('look', 'a visit did not begin', error: e, stackTrace: st);
      if (!mounted) return;
      final why = knownRefusalText(context.l10n, e) ?? context.l10n.lookEnterFailed;
      setState(() => _refused = (business: business.id, why: why));
    } finally {
      if (mounted) setState(() => _entering = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(lookOfferProvider, (_, next) {
      if (next.value case final offer?) keepOutOfSearch(out: !offer.inSearchEngines);
    });
    return Scaffold(
      appBar: pageBar(context, title: l10n.lookTitle, leading: const PageBackButton(key: ValueKey('page-back'))),
      body: SafeArea(
        child: AsyncReadBody(
          value: ref.watch(lookOfferProvider),
          onRetry: () => ref.invalidate(lookOfferProvider),
          retryKey: LookPage.retryKey,
          data: (offer) => ListView(
            padding: AppSpacing.gutterAll,
            children: [
              Text(l10n.lookIntro),
              if (offer.scenarios.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xl),
                  child: Text(l10n.lookNothing, key: const ValueKey('look-nothing')),
                ),
              for (final scenario in offer.scenarios) ..._scenario(context, scenario),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _scenario(BuildContext context, LookScenario scenario) {
    final l10n = context.l10n;
    final language = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context).textTheme;
    final days = ref.watch(personalFormatProvider).dates(DateShape.date);
    return [
      const SizedBox(height: AppSpacing.xl),
      Semantics(header: true, child: Text(scenario.name.of(language), style: theme.headlineSmall)),
      const SizedBox(height: AppSpacing.xs),
      Text(l10n.lookPeriod(days.format(scenario.firstDay), days.format(scenario.lastDay)), style: theme.bodySmall),
      const SizedBox(height: AppSpacing.sm),
      Text(scenario.about.of(language)),
      const SizedBox(height: AppSpacing.lg),
      LayoutBuilder(
        builder: (context, room) {
          final beside = (room.maxWidth / _cardWidth).floor().clamp(1, 3);
          final width = (room.maxWidth - AppSpacing.lg * (beside - 1)) / beside;
          return Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.lg,
            children: [
              for (final business in scenario.businesses)
                SizedBox(width: width, child: _card(context, scenario, business, language)),
            ],
          );
        },
      ),
    ];
  }

  Widget _card(BuildContext context, LookScenario scenario, LookBusiness business, String language) => KitCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(business.name, style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.xs),
        Text(business.about.of(language)),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final sight in business.sights.keys) _way(context, scenario, business, sight),
          ],
        ),
        if (_refused case (business: final at, :final why) when at == business.id)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Semantics(
              liveRegion: true,
              child: Text(
                why,
                key: const ValueKey('look-refused'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _way(BuildContext context, LookScenario scenario, LookBusiness business, LookSight sight) {
    final l10n = context.l10n;
    final key = LookPage.inKey(business.id, sight);
    final words = switch (sight) {
      LookSight.owner => l10n.lookAsOwner,
      LookSight.member => l10n.lookAsMember,
    };
    final go = _entering == null ? () => _enter(scenario, business, sight) : null;
    return Semantics(
      // twenty ways in say the same words: to a screen reader each says its business too
      label: l10n.lookWhere(business.name, words),
      button: true,
      enabled: go != null,
      onTap: go,
      excludeSemantics: true,
      child: FilledButton.tonal(
        key: key,
        onPressed: go,
        child: _entering == key
            ? Row(mainAxisSize: MainAxisSize.min, spacing: AppSpacing.sm, children: [const ProgressMark(), Text(words)])
            : Text(words),
      ),
    );
  }
}
