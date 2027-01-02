// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/save_vat_rates.dart';
import '../../domain/vat_catalogue.dart';
import '../../providers/money_providers.dart';
import '../widgets/vat_change_by_law_task.dart';
import '../widgets/vat_rate_editor.dart';

/// The workspace's VAT RATES (0072) — owner-only.
///
/// The screen exists because a rate is a fact about the business, not
/// something an app may guess: which supply falls under which rate is a
/// question for an accountant, and rates move. So it offers the country's
/// usual rates as a STARTING POINT and then gets out of the way.
///
/// What it deliberately does not offer is a way to change what members
/// pay: prices stay VAT-inclusive, and the tax is extracted from them.
class VatScreen extends ConsumerStatefulWidget {
  const VatScreen({super.key});

  @override
  ConsumerState<VatScreen> createState() => _VatScreenState();
}

class _VatScreenState extends ConsumerState<VatScreen> {
  List<VatRateDraft> _drafts = [];

  /// Index of the default rate, -1 while there is none.
  int _default = -1;
  bool _loaded = false;
  bool _saving = false;

  /// #4659 -- the last Save refused for want of a default rate, said under the list.
  String? _defaultProblem;

  /// #4646 -- the rates as read: Save is offered, and leaving asks, only while the drafts differ from them.
  String _stored = '';

  String get _signature => [for (final draft in _drafts) draft.signature, '$_default'].join('\n');

  bool get _dirty => _signature != _stored;

  @override
  void dispose() {
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  /// The drafts are the rates IN USE. The read answers every row: a rate
  /// that was removed stays, switched off, for the documents that name it.
  /// It is no draft, so a Save, which writes each draft as in use, cannot
  /// switch it back on.
  void _load(List<VatRate> rates) {
    final before = _drafts;
    final inUse = [for (final rate in rates) if (rate.active) rate];
    _drafts = [for (final rate in inUse) VatRateDraft(rate, locale: ref.read(appFormatProvider).locale)];
    _default = inUse.indexWhere((rate) => rate.isDefault);
    _stored = _signature;
    // The rows of before may still hold their controllers in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final draft in before) {
        draft.dispose();
      }
    });
  }

  void _add(VatRate rate) {
    setState(() {
      _drafts = [..._drafts, VatRateDraft(rate, locale: ref.read(appFormatProvider).locale)];
      // The first rate ever added is the default — there is nothing else
      // it could be.
      if (_default < 0) _default = _drafts.length - 1;
    });
  }

  void _remove(int index) {
    setState(() {
      _drafts.removeAt(index).dispose();
      if (_default == index) {
        _default = _drafts.isEmpty ? -1 : 0;
      } else if (_default > index) {
        _default--;
      }
    });
  }

  /// #985 — a change by law: the new value from a date. The old version
  /// closes on that date, the successor opens on it, the family link
  /// carries the items along, and the star moves with the family.
  Future<void> _changeByLaw(int index) async {
    final l10n = context.l10n;
    final draft = _drafts[index];
    if (draft.rate.id.isEmpty) {
      AppSnack.error(
        context,
        l10n.vatChangeNeedsSave,
      );
      return;
    }
    final now = ref.read(clockProvider).now();
    final locale = ref.read(appFormatProvider).locale;
    // #2360 — a decided change of rate comes prefilled.
    final planned = vatPlannedChangeFor(
        ref.read(currentWorkspaceProvider).value?.countryCode ?? '',
        parseDecimalInput(draft.percent.text, grouping: false)?.toDouble() ?? -1,
        on: now);
    // #4659 -- a task with the kit's date field: a wrong rate or day is said under it, and nothing typed is lost
    final change = await showVatChangeByLawTask(
      context,
      since: DateTime.parse(draft.validFrom),
      percent: planned == null ? '' : vatPercentText(planned.toPercent, locale: locale),
      day: DateTime.tryParse(planned?.from ?? '') ?? DateTime(now.year, now.month + 1),
    );
    if (change == null || !mounted) return;
    final pct = change.percent;
    final day = change.day.toIso8601String().substring(0, 10);
    final pctText = appFormatOf(context).ratePercent(pct);
    final relabelled = draft.label.text
        .replaceFirst(RegExp(r'\d+([.,]\d+)?\s*%'), pctText);
    final label = relabelled == draft.label.text
        ? '${draft.label.text} $pctText'
        : relabelled;
    setState(() {
      draft.validTo = day;
      final successor = VatRateDraft(locale: ref.read(appFormatProvider).locale, VatRate(
        label: label,
        percent: pct,
        category: draft.group.category,
        groupKey: draft.group.wire,
        outsideBase: draft.group.outsideBase,
        exemptionReason: draft.exemption.text.trim(),
        validFrom: day,
        supersedesId: draft.rate.id,
      ));
      _drafts = [..._drafts, successor];
      if (_default == index) _default = _drafts.length - 1;
    });
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;

    final rates = <VatRate>[];
    // #4659 -- what does not hold is said under its field, the rates' fields and the default under the list
    var refused = false;
    for (final (index, draft) in _drafts.indexed) {
      final label = draft.label.text.trim();
      // Both separators: a French keyboard types a comma.
      final percent =
          parseDecimalInput(draft.percent.text, grouping: false)?.toDouble();
      draft
        ..labelError = label.isEmpty ? l10n.vatRateNameRequired : null
        ..percentError = percent == null || percent < 0 || percent > 99.99 ? l10n.vatNewPercentInvalid : null;
      if (draft.labelError != null || draft.percentError != null) {
        refused = true;
        continue;
      }
      rates.add(draft.rate.copyWith(
        label: label,
        percent: percent,
        // A zero-percent rate is not category S; which zero category it is
        // follows the workspace's regime, which the server already knows.
        // #947 — the group decides the category and the base rule.
        category: draft.group.category,
        groupKey: draft.group.wire,
        outsideBase: draft.group.outsideBase,
        exemptionReason: draft.exemption.text.trim(),
        validFrom: draft.validFrom,
        validTo: draft.validTo,
        clearValidTo: draft.validTo == null,
        supersedesId: draft.supersedesId,
        isDefault: index == _default,
        active: true,
      ));
    }
    _defaultProblem = _drafts.isNotEmpty && _default < 0 ? l10n.vatNeedsDefault : null;
    refused = refused || _defaultProblem != null;
    setState(() => _saving = !refused);
    if (refused) return;
    final saved = await runGuarded(
      context,
      domain: 'money',
      message: 'vat rates save failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(saveVatRatesProvider).save(workspace.id, rates),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    // what is on the page is what was saved: Save rests while the rates are read again
    _stored = _signature;
    // What was typed is no longer what is stored: a rate added here now has
    // its identity. The drafts are taken again from the read that follows,
    // so the next Save names the saved rates instead of adding them again.
    _loaded = false;
    ref.invalidate(vatRatesProvider);
    if (!mounted) return;
    AppSnack.success(context, l10n.vatSaved);
  }

  /// Whether [rates] cannot be shown yet: none were read, or they are those of
  /// the business before, which must not be taken as drafts either.
  bool _waitsFor(AsyncValue<List<VatRate>> rates) =>
      !rates.hasValue && rates.isLoading || !_loaded && rates.isReloading;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final groupsOn = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.vatGroups);
    final historyOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.vatRateHistory);
    final ratesAsync = ref.watch(vatRatesProvider);
    final title = l10n.vatTitle;
    // #4659 -- only the first read shows the spinner: a re-read (after a Save) keeps the page, its scroll and its focus
    if (workspace == null || _waitsFor(ratesAsync)) {
      return Scaffold(
        appBar: pageBar(context, title: title),
        body: const LoadingView(),
      );
    }
    // #3680 — the editor is never loaded from a read that failed: an empty
    // list saved back would remove every rate, and the rates read before a
    // Save, saved back, would add its new rates a second time.
    if (!ratesAsync.hasValue || (!_loaded && ratesAsync.hasError)) {
      return Scaffold(
        appBar: pageBar(context, title: title),
        body: ReadFailureBanner(
          error: ratesAsync.error ?? StateError('vat rates not read'),
          onRetry: () => ref.invalidate(vatRatesProvider),
        ),
      );
    }
    if (!_loaded && !ratesAsync.isLoading) {
      _loaded = true;
      _load(ratesAsync.requireValue);
    }
    final regime = vatRegimeFromWire(workspace.vatRegime);
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );

    final declarationsOn =
        regime == VatRegime.vatRegistered &&
        ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.vatDeclarations);
    final changes = Listenable.merge([for (final draft in _drafts) draft.changes]);
    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      refreshOn: changes,
      child: Scaffold(
      appBar: pageBar(context, title: title),
      body: SectionedPage(
        id: 'vat',
        header: [
          if (regime != VatRegime.vatRegistered) _regimeHint(),
        ],
        sections: [
          PageSection(
            id: 'rates',
            title: l10n.vatRatesTile,
            description: regime == VatRegime.vatRegistered ? l10n.vatIntro : l10n.vatIntroNotCharged,
            padded: true,
            children: [
              if (_drafts.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Text(l10n.vatEmpty, key: const ValueKey('vat-empty')),
                ),
              for (final (index, draft) in _drafts.indexed)
                VatRateRow(
                  key: ValueKey('vat-rate-$index'),
                  index: index,
                  draft: draft,
                  isDefault: index == _default,
                  options: (groupsOn: groupsOn, historyOn: historyOn),
                  actions: _rowActions(index, draft),
                ),
              if (_defaultProblem case final problem?)
                Text(problem, key: const ValueKey('vat-default-problem'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              // The version windows, only where a rate has one.
              if (historyOn) VatRateValidityLines(drafts: _drafts),
              if (groupsOn) VatExemptionFields(drafts: _drafts),
              _addRow(workspace.countryCode),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.vatKeptRate, style: muted),
            ],
          ),
          if (groupsOn)
            PageSection(
              id: 'groups',
              title: l10n.vatGroupExamples,
              help: HelpDot(
                l10n.helpTopicVat,
                anchor: MoneyHelpAnchor.moneyVatGroups,
              ),
              padded: true,
              children: [VatGroupExamples(countryCode: workspace.countryCode)],
            ),
        ],
        actions: [
          // The periodic return, one tap from where VAT lives.
          // #4655 — the declarations open for the owner or who reads the finances.
          if (declarationsOn && _readsDeclarations) _declarationsButton(),
          // #4646 -- offered only when a rate differs from what is stored
          ListenableBuilder(
            listenable: changes,
            builder: (context, _) => FilledButton(
              key: const ValueKey('vat-save'),
              onPressed: _saving || !_dirty ? null : _save,
              child: Text(l10n.commonSave),
            ),
          ),
        ],
      ),
    ),
    );
  }

  VatRateRowActions _rowActions(int index, VatRateDraft draft) =>
      VatRateRowActions(
        onGroup: (g) => setState(() => draft.group = g ?? draft.group),
        onChangeByLaw: () => _changeByLaw(index),
        onDefault: () => setState(() => _default = index),
        onRemove: () => _remove(index),
      );

  /// A blank rate; the country's usual rates while there is none yet; the
  /// country's caveats.
  Widget _addRow(String countryCode) {
    final l10n = context.l10n;
    final catalogue = vatCatalogueFor(countryCode, on: ref.read(clockProvider).now());
    final catalogueNote = vatCatalogueNote(countryCode, on: ref.read(clockProvider).now());
    // #3948 — the actions wrap within the form's measure.
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      TextButton.icon(
        key: const ValueKey('vat-add-rate'),
        onPressed: () => _add(const VatRate(label: '', percent: 0)),
        icon: const Icon(Icons.add),
        label: Text(l10n.vatAddRate),
      ),
      // Only where the app actually knows the country's rates, and
      // only as a first draft the owner then edits.
      if (catalogue.isNotEmpty && _drafts.isEmpty)
        TextButton(
          key: const ValueKey('vat-seed'),
          onPressed: () {
            for (final rate in catalogue) {
              _add(rate);
            }
          },
          child: Text(
            l10n.vatSeedWithRates(
              catalogue
                  .map((r) => appFormatOf(context).ratePercent(r.percent))
                  .join(', '),
            ),
          ),
        ),
      // Country caveats (US sales tax, Canadian provinces, the Swiss
      // accommodation rate).
      if (catalogueNote != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            catalogueNote,
            key: const ValueKey('vat-catalogue-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ]);
  }

  /// #4655 — whether the declarations page opens for the person: the owner, or who reads the finances.
  bool get _readsDeclarations =>
      (ref.watch(myMemberProvider).value?.actsAsOwner ?? false) ||
      ref.watch(mayViewFinancesProvider);

  /// Why the invoices show no VAT, with the way to the page that changes it for a person who may open that page.
  Widget _regimeHint() {
    final l10n = context.l10n;
    final mayChange = ref.watch(mayChangeLegalIdentityProvider);
    return InlineBanner(
      key: const ValueKey('vat-regime-hint'),
      icon: Icons.info_outline,
      severity: InlineBannerSeverity.info,
      text: l10n.vatRegimeHint,
      actionLabel: mayChange ? l10n.invoiceEInvoiceGapsOpenIdentity : null,
      onAction: mayChange ? () => context.push(Routes.legalIdentity) : null,
    );
  }

  Widget _declarationsButton() {
    final l10n = context.l10n;
    return OutlinedButton.icon(
      key: const ValueKey('vat-declarations-button'),
      onPressed: () => context.go(Routes.vatDeclarations),
      icon: const Icon(Icons.receipt_long_outlined),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(l10n.vatDeclTitle)),
          HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatDeclaration),
        ],
      ),
    );
  }
}
