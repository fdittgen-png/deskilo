// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The examples for visitors, on the operator's Diagnostics page below the businesses at rest: the scenarios with what is shown of
// each, what could be shown, how many came, and the way to load a scenario. The server tells it only after the second factor.
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_drop.dart';
import '../../../../core/files/file_picker.dart';
import '../../../../core/files/picked_file_read.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/shown_business.dart';
import '../../providers/businesses_at_rest_providers.dart';
import 'second_factor_sheet.dart';

/// The days with visitors that are listed; the server keeps more.
const _daysListed = 7;

/// The examples for visitors. Nothing on a server that does not know them.
class ShownBusinessesSection extends ConsumerWidget {
  const ShownBusinessesSection({super.key});

  /// Asks for the second factor, does [act] and says what came of it: [done], or why not.
  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() act, String done) async {
    final l10n = context.l10n;
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    final problem = await guardSave(
      domain: 'instance',
      message: 'example for visitors not changed',
      action: act,
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.businessRestNotDone,
    );
    if (!context.mounted) return;
    problem == null ? AppSnack.success(context, done) : AppSnack.error(context, problem);
  }

  /// What the file of a scenario is picked or dropped as.
  static XTypeGroup _files(AppLocalizations l10n) =>
      XTypeGroup(label: l10n.shownBusinessFileType, extensions: const [lookScenarioExtension], mimeTypes: const ['application/json']);

  /// Lets the operator choose the file of a scenario.
  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final picked = await ref.read(filePickerProvider)(_files(context.l10n));
    if (picked != null && context.mounted) await _load(context, ref, picked);
  }

  /// Keeps the scenario of [picked], or says why not.
  Future<void> _load(BuildContext context, WidgetRef ref, XFile picked) async {
    final l10n = context.l10n;
    final text = await contentOrSay(context, readPickedText(picked, maxBytes: lookScenarioMaxBytes));
    if (text == null || !context.mounted) return;
    final file = lookScenarioIn(text);
    if (file == null) return AppSnack.error(context, l10n.refusalLookFileFormat);
    await _act(context, ref, () => ref.read(saveLookScenarioProvider)(file), l10n.shownBusinessLoaded);
  }

  /// Says what showing [business] means, and does it.
  Future<void> _show(BuildContext context, WidgetRef ref, ShowableBusiness business, List<LookScenario> scenarios) async {
    final l10n = context.l10n;
    final scenario = await showShowBusiness(context, business.name, scenarios);
    if (scenario == null || !context.mounted) return;
    await _act(context, ref, () => ref.read(showBusinessProvider)(business.id, scenario), l10n.shownBusinessShownNow(business.name));
  }

  /// Takes [business] away. It is not asked before: showing it again is one press.
  Future<void> _hide(BuildContext context, WidgetRef ref, ShownBusiness business) =>
      _act(context, ref, () => ref.read(hideBusinessProvider)(business.id), context.l10n.shownBusinessHidden(business.name));

  /// Asks for the second factor and reads both lists with it.
  Future<void> _unlock(BuildContext context, WidgetRef ref) async {
    if (await SecondFactorSheet.ask(context, ref) && context.mounted) ref.read(readRestingAgainProvider)();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<ShownBusinesses?>.part(
      value: ref.watch(shownBusinessesProvider),
      onRetry: ref.read(readRestingAgainProvider),
      data: (now) => now == null
          ? const SizedBox.shrink()
          : Column(
              key: const ValueKey('shown-businesses'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Flexible(child: SectionHeading(l10n.shownBusinessTitle, padding: EdgeInsets.zero)),
                    HelpDot(l10n.shownBusinessTitle, anchor: HelpAnchor.advancedVisitors, key: const ValueKey('shown-businesses-help')),
                  ],
                ),
                Text(l10n.shownBusinessText),
                const SizedBox(height: AppSpacing.sm),
                if (now.locked) ...[
                  Text(l10n.businessRestLocked),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton(
                    key: const ValueKey('shown-businesses-show'),
                    onPressed: () => _unlock(context, ref),
                    child: Text(l10n.shownBusinessOpenList),
                  ),
                ] else
                  ..._told(context, ref, now),
              ],
            ),
    );
  }

  /// What the server told: each scenario with its businesses, what could be shown, and the visitors.
  List<Widget> _told(BuildContext context, WidgetRef ref, ShownBusinesses now) {
    final l10n = context.l10n;
    return [
      if (now.scenarios.isEmpty) Text(l10n.shownBusinessNoScenario, key: const ValueKey('shown-businesses-no-scenario')),
      for (final scenario in now.scenarios)
        _Scenario(
          scenario: scenario,
          shown: [for (final b in now.shown) if (b.scenario == scenario.key) b],
          onHide: (business) => _hide(context, ref, business),
        ),
      FileDropZone(
        typeGroup: _files(l10n),
        onFile: (file) => _load(context, ref, file),
        child: OutlinedButton(
          key: const ValueKey('shown-business-load'),
          onPressed: () => _pick(context, ref),
          child: Text(l10n.shownBusinessLoad),
        ),
      ),
      if (now.scenarios.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        Text(l10n.shownBusinessCouldBe, style: Theme.of(context).textTheme.titleSmall),
        if (now.couldBe.isEmpty) Text(l10n.shownBusinessCouldBeNone, key: const ValueKey('shown-businesses-none-left')),
        for (final business in now.couldBe)
          _Showable(
            business: business,
            onShow: () => _show(context, ref, business, [
              for (final s in now.scenarios)
                if (business.scenarios.contains(s.key)) s,
            ]),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.shownBusinessCame, style: Theme.of(context).textTheme.titleSmall),
        if (now.days.isEmpty) Text(l10n.shownBusinessCameNobody, key: const ValueKey('shown-businesses-nobody')),
        for (final d in now.days.take(_daysListed))
          Text(l10n.shownBusinessCameDay(appFormatOf(context).isoDay(d.day), d.visitors, d.visits)),
      ],
    ];
  }
}

/// One scenario: its name, its days, how many of its businesses are shown, and each of these.
class _Scenario extends StatelessWidget {
  const _Scenario({required this.scenario, required this.shown, required this.onHide});

  final LookScenario scenario;
  final List<ShownBusiness> shown;
  final void Function(ShownBusiness business) onHide;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Padding(
      key: ValueKey('look-scenario-${scenario.key}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_nameOf(context, scenario), style: Theme.of(context).textTheme.titleMedium),
          Text(
            l10n.shownBusinessDays(
              format.isoDay(scenario.firstDay),
              format.isoDay(scenario.lastDay),
              shown.length,
              scenario.businesses.length,
            ),
          ),
          for (final business in shown)
            Padding(
              key: ValueKey('shown-business-${business.id}'),
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(business.name, style: Theme.of(context).textTheme.titleSmall),
                  Text(_stateText(l10n, business, format.date(business.since))),
                  Text(switch (business.member) {
                    final member? => l10n.shownBusinessEyesBoth(business.owner, member),
                    null => l10n.shownBusinessEyesOwner(business.owner),
                  }),
                  TextButton(
                    key: ValueKey('shown-business-hide-${business.id}'),
                    onPressed: () => onHide(business),
                    child: Text(l10n.shownBusinessHide),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Whether visitors get into [business], shown [since] a day, and what keeps them out.
String _stateText(AppLocalizations l10n, ShownBusiness business, String since) {
  if (business.open) return l10n.shownBusinessOpen(since);
  return business.waitsFor.isEmpty ? l10n.shownBusinessClosed : l10n.shownBusinessWaits(business.waitsFor.join(', '));
}

/// The name of [scenario] in the reader's language.
String _nameOf(BuildContext context, LookScenario scenario) => scenario.nameIn(Localizations.localeOf(context).languageCode);

/// A test business at rest: the way to show it, or that no scenario names it.
class _Showable extends StatelessWidget {
  const _Showable({required this.business, required this.onShow});

  final ShowableBusiness business;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(business.name, style: Theme.of(context).textTheme.titleSmall),
        if (business.scenarios.isEmpty)
          Text(context.l10n.shownBusinessNotNamed)
        else
          TextButton(
            key: ValueKey('shown-business-show-${business.id}'),
            onPressed: onShow,
            child: Text(context.l10n.shownBusinessShow),
          ),
      ],
    ),
  );
}

/// Says what showing the business called [name] means and, when more than one of [scenarios] names it, asks for which; the key of
/// the scenario when the person wants it, else null.
@visibleForTesting
Future<String?> showShowBusiness(BuildContext context, String name, List<LookScenario> scenarios) {
  final l10n = context.l10n;
  var chosen = scenarios.first.key;
  return showAppDialog<String>(
    context: context,
    builder: (ask) => AlertDialog(
      key: const ValueKey('shown-business-ask'),
      scrollable: true,
      title: Text(l10n.shownBusinessShow),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.shownBusinessAsk(name)),
          if (scenarios.length > 1) ...[
            const SizedBox(height: AppSpacing.md),
            Text(l10n.shownBusinessWhich),
            StatefulBuilder(
              builder: (context, again) => AppRadioRows<String>(
                key: const ValueKey('shown-business-scenarios'),
                rows: [
                  for (final s in scenarios)
                    AppRadioRow(value: s.key, key: ValueKey('shown-business-in-${s.key}'), title: Text(_nameOf(context, s))),
                ],
                selected: chosen,
                onSelected: (key) => again(() => chosen = key),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('shown-business-cancel'),
          onPressed: () => Navigator.of(ask).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('shown-business-confirm'),
          onPressed: () => Navigator.of(ask).pop(chosen),
          child: Text(l10n.shownBusinessShow),
        ),
      ],
    ),
  );
}
