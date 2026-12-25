// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/workspace_currency.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/fee_band.dart';
import '../../domain/package.dart';
import '../../domain/subscription_levels.dart';
import '../../providers/money_providers.dart';
import '../widgets/billing_bands_table.dart';
import '../widgets/billing_editor_sections.dart' show BillingVatHint;
import '../widgets/billing_levels_table.dart';
import '../widgets/billing_one_fee.dart';
import '../widgets/billing_packages_section.dart';
import '../widgets/billing_place_prices.dart';
import '../widgets/carnets_editor.dart';
import '../widgets/vat_rate_field.dart';

/// Owner-only billing editor (#128, ADR 0008): the fee bands pricing the
/// percentage subscriptions, and the subscription levels members may pick
/// from. Replaces the plans editor.
class BillingScreen extends ConsumerWidget {
  const BillingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final bandsAsync = ref.watch(feeBandsProvider);
    final levelsAsync = ref.watch(subscriptionLevelsProvider);
    final packagesAsync = ref.watch(allPackagesProvider);

    final appBar = pageBar(context, title: l10n.billingTitle);
    // #4651 -- the editor stays mounted while its reads reload (after a Save, a business read again): its scroll, what
    // is typed and the drafts stay; only a read with nothing to show gives way to the failure or the progress
    return switch ((bandsAsync.value, levelsAsync.value, packagesAsync.value)) {
      (final bands?, final levels?, final packages?) =>
        _BillingEditor(
          appBar: appBar,
          bands: bands,
          levels: levels,
          packages: packages,
        ),
      _ when (bandsAsync.error ?? levelsAsync.error ?? packagesAsync.error) != null => Scaffold(
        body: ReadFailureBanner(
          error: (bandsAsync.error ?? levelsAsync.error ?? packagesAsync.error)!,
          onRetry: () => ref
            ..invalidate(feeBandsProvider)
            ..invalidate(subscriptionLevelsProvider)
            ..invalidate(allPackagesProvider),
        ),
        appBar: appBar,
      ),
      _ => Scaffold(appBar: appBar, body: const LoadingView()),
    };
  }
}

class _BillingEditor extends ConsumerStatefulWidget {
  const _BillingEditor({
    required this.bands,
    required this.levels,
    required this.packages,
    required this.appBar,
  });

  final PreferredSizeWidget appBar;

  final List<FeeBand> bands;
  final SubscriptionLevels levels;
  final List<Package> packages;

  @override
  ConsumerState<_BillingEditor> createState() => _BillingEditorState();
}

class _BillingEditorState extends ConsumerState<_BillingEditor> {
  late final List<BillingBandDraft> _bands;
  late final Set<int> _enabledPresets;
  late final List<int> _extraLevels;
  late bool _allowCustom;

  /// One Save for the page (#3072): what each block looked like when it was
  /// last loaded or saved, so the page knows whether it holds unsaved edits
  /// and a Save only sends the blocks that changed.
  late String _savedBands, _savedLevels, _savedVat;
  bool _saving = false;

  /// Unsaved tariff-rate pick (#542); null = show the stored one.
  String? _tariffVatRateDraft;

  @override
  void initState() {
    super.initState();
    _bands = widget.bands.isEmpty
        ? [BillingBandDraft(toPct: 100, feeCents: 0, overageCents: 0)]
        : [
            for (final band in widget.bands) BillingBandDraft.of(band),
          ];
    _enabledPresets = {...widget.levels.enabledPresets};
    _extraLevels = [...widget.levels.extraLevels]..sort();
    _allowCustom = widget.levels.allowCustom;
    _savedBands = _bandsSignature;
    _savedLevels = _levelsSignature;
    _savedVat = _tariffVatRateId;
  }

  String get _bandsSignature =>
      [for (final b in _bands) '${b.toPct}/${b.feeCents}/${b.overageCents}']
          .join(';');

  String get _levelsSignature =>
      '${(_enabledPresets.toList()..sort()).join(',')}|'
      '${_extraLevels.join(',')}|$_allowCustom';

  /// What the page's Save sends differs from what is stored: Save is offered only then (#4646).
  bool get _unsaved =>
      _bandsSignature != _savedBands ||
      _levelsSignature != _savedLevels ||
      _tariffVatRateId != _savedVat;

  /// Shared guard of every editor save: traced failure + generic error
  /// snackbar; true = proceed to invalidate/confirm.
  Future<bool> _run(String message, Future<void> Function() action) {
    final l10n = context.l10n;
    return runGuarded(
      context,
      domain: 'money',
      message: message,
      errorText: l10n.workspaceGenericError,
      action: action,
    );
  }

  void _showSaved() {
    final l10n = context.l10n;
    AppSnack.success(context, l10n.pricingSaved); // #4646 the confirmation names what was saved
  }

  // ---- fee bands ----------------------------------------------------------

  /// Puts the [corrected] draft in the place of band [index]; what was said about the old one goes with it.
  void _setBand(int index, BillingBandDraft corrected) => setState(() => _bands[index] = corrected);

  void _addBand() {
    // Split the last band at its midpoint; the owner adjusts the boundary
    // in place afterwards.
    final from = _bands.length < 2 ? 0 : (_bands[_bands.length - 2].toPct ?? 0);
    final newTo = from + (100 - from) ~/ 2;
    if (newTo <= from || newTo >= 100) return;
    setState(() => _bands.insert(_bands.length - 1, _bands.last.endingAt(newTo)));
  }

  void _removeBand(BillingBandDraft draft) {
    // Deleting a row removes ITS lower boundary (the "from X %" the owner
    // sees on that row): the range merges into the PREVIOUS band, whose
    // upper bound extends. Merging forward instead made the NEXT row's
    // boundary vanish while the deleted row's label survived — reading as
    // "I deleted 25% but it deleted the 50%". The first row has no
    // previous band, so it keeps merging forward (its 0% is fixed).
    if (_bands.length <= 1) return;
    final index = _bands.indexOf(draft);
    setState(() {
      if (index > 0) {
        // Replace (not mutate) the previous draft: the row is keyed by
        // draft identity, so a fresh object rebuilds its boundary field
        // with the new initialValue.
        final previous = _bands[index - 1];
        _bands[index - 1] = previous.endingAt(draft.toPct)
          ..problems.addAll(previous.problems.difference({BillingBandField.to}));
      }
      _bands.remove(draft);
    });
  }

  /// Validates the drafts and returns the full band list, or null when the
  /// boundaries do not tile (0, 100] with valid fees.
  List<FeeBand>? _validatedBands() {
    final bands = <FeeBand>[];
    var from = 0;
    var holds = true;
    for (final draft in _bands) {
      final to = identical(draft, _bands.last) ? 100 : draft.toPct;
      final fee = draft.feeCents;
      final overage = draft.overageCents;
      // #4651 -- each field that does not hold is kept on its draft and said under that field
      draft.problems
        ..clear()
        ..addAll({
          if (to == null || to <= from || to > 100) BillingBandField.to,
          if (fee == null) BillingBandField.fee,
          if (overage == null) BillingBandField.overage,
        });
      if (to == null || fee == null || overage == null || draft.problems.isNotEmpty) {
        holds = false;
        if (to != null && to > from) from = to;
        continue;
      }
      bands.add(
        FeeBand(
          id: '',
          workspaceId: '',
          fromPct: from,
          toPct: to,
          feeCents: fee,
          overageFeeCents: overage,
        ),
      );
      from = to;
    }
    if (!holds || from != 100) return null;
    return bands;
  }

  /// The page's one Save (#3072): the fee bands, the levels and the
  /// tariff rate, each only when it changed. A refused or failed block stops
  /// the rest and leaves everything typed where it is.
  Future<void> _saveAll() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null || _saving) return;
    final bands = _validatedBands();
    setState(() => _saving = bands != null);
    if (bands == null) return;
    final commands = ref.read(commercialTermsProvider);
    try {
      if (_bandsSignature != _savedBands) {
        if (!await _run('fee band save failed',
            () => commands.replaceFeeBands(workspace.id, bands))) {
          return;
        }
        _savedBands = _bandsSignature;
        ref.invalidate(feeBandsProvider);
      }
      if (_levelsSignature != _savedLevels) {
        final levels = SubscriptionLevels(
          enabledPresets: _enabledPresets.toList()..sort(),
          extraLevels: List.of(_extraLevels),
          allowCustom: _allowCustom,
        );
        if (!await _run('subscription levels save failed',
            () => commands.setSubscriptionLevels(workspace.id, levels))) {
          return;
        }
        _savedLevels = _levelsSignature;
        ref.invalidate(subscriptionLevelsProvider);
      }
      if (_tariffVatRateId != _savedVat) {
        final vatRateId = _tariffVatRateId;
        if (!await _run(
            'tariff vat save failed',
            () => ref
                .read(workspaceRepositoryProvider)
                .setSubscriptionVatRate(workspace.id, vatRateId))) {
          return;
        }
        _savedVat = vatRateId;
        ref.invalidate(currentWorkspaceProvider);
      }
      if (mounted) _showSaved();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---- subscription levels ------------------------------------------------

  /// #4689 -- a level added from its task: a suggested one is offered, another joins the business's own.
  void _addLevel(int value) => setState(() {
    if (SubscriptionLevels.presets.contains(value)) {
      _enabledPresets.add(value);
    } else if (!_extraLevels.contains(value)) {
      _extraLevels
        ..add(value)
        ..sort();
    }
  });

  void _openLevel(LevelRow row) => BillingLevelTask(
    row: row,
    onOffered: (on) => setState(() => on ? _enabledPresets.add(row.pct) : _enabledPresets.remove(row.pct)),
    onRemove: () => setState(() => _extraLevels.remove(row.pct)),
  ).open(context);

  /// #4689 -- a band corrected in its task beside the table; the draft is replaced, never changed in place.
  void _openBand(int index) {
    final draft = _bands[index];
    final isLast = index == _bands.length - 1;
    unawaited(BillingBandTask(
      draft: draft,
      from: index == 0 ? 0 : _bands[index - 1].toPct ?? 0,
      upTo: isLast ? 100 : (_bands[index + 1] == _bands.last ? 99 : (_bands[index + 1].toPct ?? 100) - 1),
      isLast: isLast,
      currencyCode: ref.read(currentWorkspaceProvider).value?.currencyCode ?? WorkspaceCurrency.code,
      overage: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking),
      onDone: (corrected) => _setBand(index, corrected),
      onRemove: isLast ? null : () => _removeBand(draft), // #194 the last band ends at 100 % and stays
    ).open(context));
  }

  // ---- build --------------------------------------------------------------

  /// The rate id the TARIFF (fee bands) taxes at: the unsaved pick, else
  /// the workspace's stored choice; '' = the workspace default (#542).
  String get _tariffVatRateId =>
      _tariffVatRateDraft ??
      ref.read(currentWorkspaceProvider).value?.subscriptionVatRateId ??
      '';

  /// The tariff's VAT percent, or null when the regime charges no VAT —
  /// the per-amount "incl. VAT x" helpers hang off it (#537/#542).
  double? get _tariffVatPercent {
    if (ref.read(currentWorkspaceProvider).value?.vatRegime !=
        'vat_registered') {
      return null;
    }
    final rates = ref.read(vatRatesProvider).settled ?? const <VatRate>[]; // empty-ok: an unread rate shows no "incl. VAT" helper, never a wrong one
    final chosen = _tariffVatRateId;
    // An inactive/unknown chosen rate falls back to the default — the
    // services resolution, mirrored server-side (0109).
    final rate = (chosen.isEmpty
            ? null
            : rates.where((r) => r.id == chosen && r.active).firstOrNull) ??
        rates.where((r) => r.isDefault && r.active).firstOrNull;
    return rate == null || rate.percent <= 0 ? null : rate.percent;
  }

  /// "incl. VAT 41,67 €" for a gross amount at the tariff rate (#537), #4652 in the reader's format and currency.
  String? _vatShare(AppLocalizations l10n, int? cents) {
    final percent = _tariffVatPercent;
    if (percent == null || cents == null || cents <= 0) return null;
    final share = appFormatOf(context).moneyIn(WorkspaceCurrency.code).formatMinor(vatSplit(cents, percent).vatCents);
    return l10n.vatShareAmount(share);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final chargesVat = workspace != null && vatRegimeFromWire(workspace.vatRegime) == VatRegime.vatRegistered;
    final rates = ref.watch(vatRatesProvider).value ?? const <VatRate>[]; // empty-ok: an unread rate shows no "incl. VAT" helper, never a wrong one
    final features = ref.watch(enabledFeaturesSyncProvider);
    final places = features.contains(WorkspaceFeature.placeBooking);
    // without places one stored fee is the same for everybody; several stay a table, so none is lost
    final oneFee = !places && widget.bands.length <= 1 && _bands.length == 1;
    // #537 -- the one VAT fact this whole page's prices share: they are GROSS, taxed at the tariff's rate
    // (#542: configurable, default = the workspace default).
    final vatHint = BillingVatHint(chargesVat: chargesVat, rates: rates, tariffRateId: _tariffVatRateId);
    // #542 -- the rate the tariff amounts tax at: a row of the fees' card.
    final vatRate = VatRateField(
      dropdownKey: const ValueKey('billing-tariff-vat'),
      rates: rates,
      value: _tariffVatRateId,
      onChanged: (id) => setState(() => _tariffVatRateDraft = id),
    );
    Widget help(String anchor) => HelpDot(l10n.helpTopicBilling, anchor: anchor);
    // #4644 -- the page's sections, each name beside its card at the desk; the one Save (#3072) in the page's action
    // bar, in view whatever the scroll; the add rows of packages and carnets create records of their own.
    final page = SectionedPage(
      id: 'billing',
      sections: [
        if (oneFee) PageSection(
          id: 'bands',
          title: l10n.billingBandFee,
          help: help(HelpAnchor.billingFeeBands),
          padded: true,
          children: [
            BillingOneFee(
              key: const ValueKey('billing-one-fee'),
              draft: _bands.first,
              currencyCode: workspace?.currencyCode ?? WorkspaceCurrency.code,
              onChanged: (typed) => _setBand(0, typed),
            ),
            vatHint,
            vatRate,
          ],
        ) else PageSection(
          id: 'bands',
          title: l10n.billingFeeBands,
          help: help(HelpAnchor.billingFeeBands),
          action: TextButton.icon(
            key: const ValueKey('billing-add-band'),
            onPressed: _addBand,
            icon: const Icon(Icons.add),
            label: Text(l10n.billingAddBand),
          ),
          padded: true,
          children: [
            vatHint,
            // #4689 -- the bands as a table; a band is corrected in a task beside it
            BillingBandsTable(
              bands: _bands,
              currencyCode: workspace?.currencyCode ?? WorkspaceCurrency.code,
              vatShare: (cents) => _vatShare(l10n, cents),
              overage: places,
              onOpen: _openBand,
              onRemove: (i) => _removeBand(_bands[i]),
            ),
            vatRate,
          ],
        ),
        if (!oneFee) PageSection(
          id: 'levels',
          title: l10n.billingLevels,
          help: help(HelpAnchor.billingLevels),
          action: TextButton.icon(
            key: const ValueKey('billing-new-level'),
            onPressed: () => BillingNewLevelTask(
              listed: {..._enabledPresets, ..._extraLevels},
              onAdd: _addLevel,
            ).open(context),
            icon: const Icon(Icons.add),
            label: Text(l10n.billingAddLevel),
          ),
          padded: true,
          children: [
            // #4689 -- the levels as a table; one changed or added in a task beside it
            BillingLevelsTable(rows: levelRows(_enabledPresets, _extraLevels), onOpen: _openLevel),
            SwitchListTile(
              key: const ValueKey('billing-allow-custom'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.billingAllowCustom),
              value: _allowCustom,
              onChanged: (v) => setState(() => _allowCustom = v),
            ),
          ],
        ),
        // days are used up by bookings of a place: without places there is nothing to buy more of
        if (places) PageSection(
          id: 'packages',
          title: l10n.billingPackages,
          description: l10n.billingPackagesHint,
          help: help(HelpAnchor.billingPackages),
          padded: true,
          children: [
            // #4650 -- the packages, their filter and the add row keep their own state
            BillingPackagesSection(
              workspaceId: workspace?.id,
              packages: widget.packages,
              currencyCode: workspace?.currencyCode ?? WorkspaceCurrency.code,
              chargesVat: chargesVat,
              rates: rates,
            ),
          ],
        ),
        // #4916 -- each place's own price, read from its plan, so an invoice's line can be checked here.
        if (places)
          PageSection(
            id: 'place-prices',
            title: l10n.billingPlacePrices,
            description: l10n.billingPlacePricesHint,
            padded: true,
            children: [BillingPlacePrices(currencyCode: workspace?.currencyCode ?? WorkspaceCurrency.code)],
          ),
        // #3863 -- a carnet is spent by place bookings, so only with places.
        if (places && features.contains(WorkspaceFeature.carnets))
          PageSection(
            id: 'carnets',
            title: l10n.carnetsTitle,
            padded: true,
            children: const [CarnetsEditor()], // #1279
          ),
      ],
      actions: [_save(l10n)],
    );
    return UnsavedChangesGuard(
      isDirty: () => _unsaved,
      child: Scaffold(appBar: widget.appBar, body: page),
    );
  }

  /// The one Save, offered only while a setting differs from what is stored (#4646).
  Widget _save(AppLocalizations l10n) => FilledButton.icon(
        key: const ValueKey('billing-save'),
        onPressed: _saving || !_unsaved ? null : _saveAll,
        icon: Icon(_saving ? Icons.hourglass_top : Icons.save),
        label: Text(l10n.commonSave),
      );
}
