// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #123/#3552 — the one service editor, opened from the services screen and
// from the setup guide's services step: name, price, VAT rate and place of
// supply, and what the service says about itself — a description, how long
// it takes, its category (the workspace's existing categories proposed) and
// whether it is shown on the public page.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show SameIntent;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/moved_values.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_service.dart';
import '../../domain/service_item.dart';
import '../../domain/service_saved_values.dart';
import '../../providers/bank_statement_providers.dart'
    show WorkspaceFeature, currentWorkspaceProvider, enabledFeaturesSyncProvider, kindFirstSessionOfferProvider,
        readyWorkspaceContextProvider;
import '../../providers/class_times_follow_provider.dart';
import '../../providers/credit_providers.dart' show spaceCurrencyProvider;
import '../../providers/goods_form_provider.dart';
import '../../providers/money_providers.dart';
import '../../providers/service_sale_unit_provider.dart' show serviceSaleUnitSaverProvider;
import 'service_choice_fields.dart';
import 'service_form_values.dart';
import 'service_moved_words.dart';
import 'service_offer_terms_fields.dart';
import 'service_own_words_fields.dart';
import 'service_promotion_fields.dart';
import 'service_session_fields.dart';
import 'vat_rate_field.dart';

/// Opens and saves the service editor.
abstract final class ServiceEditor {
  /// Edits [service], or creates one when it is null, in the current
  /// workspace; its category is picked among the business's own (#4529).
  /// Answers the id of what was saved; null when the sheet was left. A refused save leaves it open with what was typed.
  /// A service whose stock is kept is changed in the form for goods; [besideGoods] opens the sheet for the rest of it
  /// ([openBesideGoods]).
  static Future<String?> open(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    ServiceItem? service,
    bool besideGoods = false,
  }) async {
    final goodsForm = service != null && service.stockable && !besideGoods ? ref.read(goodsFormOpenerProvider) : null;
    if (goodsForm != null) {
      String? saved;
      final changed = await goodsForm(
        context,
        ref,
        workspaceId: workspaceId,
        serviceId: service!.id,
        onServiceSettings: () async => saved = await openBesideGoods(context, ref, workspaceId: workspaceId, serviceId: service.id) ?? saved,
      );
      return changed ? service.id : saved;
    }
    final l10n = context.l10n;
    // #4546 -- the sale unit picked in the sheet; null while it is left as read
    final saleUnit = ValueNotifier<String?>(null);
    // #3614 — a standard task: a side panel beside the table at the desk.
    final saved = await showTask<ServiceItem>(
      context,
      size: TaskSize.standard,
      builder: (context) => _ServiceSheet(
        service: service,
        workspaceId: workspaceId,
        saleUnit: saleUnit,
        goods: besideGoods,
      ),
    );
    final picked = saleUnit.value;
    saleUnit.dispose();
    if (saved == null || !context.mounted) return null;
    final saver = ref.read(serviceSaleUnitSaverProvider);
    // a new service is there to be given its unit once it is saved
    if (picked != null && saver != null && (service != null || picked.isNotEmpty)) {
      await runGuarded(
        context,
        domain: 'money',
        message: 'service sale unit save failed',
        errorText: l10n.servicesSaveFailed,
        action: () => saver(workspaceId: workspaceId, serviceId: saved.id, unit: picked),
      );
    }
    await savedTo(ref, const ['services']);
    // the times planned already keep the places and the room they were planned with
    if (service != null && context.mounted) {
      await ref.read(classTimesFollowProvider)?.call(context, ref, workspaceId: workspaceId, before: service, after: saved);
    }
    return saved.id;
  }

  /// What the form for goods does not hold of the service [serviceId]: its category, its promotion, the public page and
  /// whether it is active. The service is read at that moment, so nothing saved since is put back.
  static Future<String?> openBesideGoods(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String serviceId,
  }) async {
    final service = await guardRead<ServiceItem?>(
      domain: 'money',
      message: 'the service of an item could not be read',
      read: () async => (await ref.refresh(allServicesProvider.future)).where((s) => s.id == serviceId).firstOrNull,
      fallback: (_) => null,
    );
    if (!context.mounted) return null;
    if (service == null) {
      AppSnack.error(context, context.l10n.stockReadFailed);
      return null;
    }
    return open(context, ref, workspaceId: workspaceId, service: service, besideGoods: true);
  }
}

/// The fields of a service; for [goods] only those the form for goods does not hold.
class _ServiceSheet extends ConsumerStatefulWidget {
  const _ServiceSheet({this.service, required this.workspaceId, required this.saleUnit, this.goods = false});

  final bool goods;
  final ValueNotifier<String?> saleUnit;
  final ServiceItem? service;
  final String workspaceId;

  @override
  ConsumerState<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends ConsumerState<_ServiceSheet> {
  /// #3637 -- the business's country by name where no deposit is invoiced there; null where one is, or while unknown.
  String? _depositUnavailableIn(BuildContext context) {
    final country = ref.watch(currentWorkspaceProvider).value?.countryCode;
    final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
    if (country == null || reference == null || reference.depositInvoiceSupported(country)) return null;
    return localizedCountryName(context.l10n, country);
  }

  /// What the fields hold.
  late final ServiceFormValues _held = ServiceFormValues(
    widget.service,
    // #3864 — a new service starts from the business's own switches.
    supplyClass: widget.service?.supplyClass ?? newServiceSupplyClassIn(ref),
  )..addListener(_shown);

  /// Shows a value that has no controller of its own.
  void _shown() => setState(() {});

  /// #3552 — each problem under its own field.
  Set<ServiceProblem> _problems = const {};

  /// What somebody else changed since the form was opened, found when it was saved.
  late final _moved = MovedValues(put: (value) => _held.put(value, appFormatOf(context)), again: () => unawaited(_submit()));

  /// The request a new service is made under: the same words again after a lost answer make it once.
  final _intent = SameIntent();

  /// Why the last save did not go through; null when nothing is to be said.
  String? _refused;
  bool _saving = false;

  bool get _promotionsOn => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.promotions);

  bool get _sessionsOn => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions);

  @override
  void dispose() {
    _held.dispose();
    _moved.dispose();
    super.dispose();
  }

  /// Saves what the form holds when it can be saved, and closes the form once it is.
  Future<void> _submit() async {
    if (_saving) return;
    final draft = _held.draft(
      appFormatOf(context),
      promotions: _promotionsOn,
      sessions: _sessionsOn && !widget.goods,
      // for goods the price is not asked here: the promotion is held against the stored one
      storedPrice: widget.goods ? widget.service!.priceCents : null,
    );
    final problems = serviceProblems(draft);
    setState(() {
      _problems = problems;
      _refused = null;
      _saving = problems.isEmpty;
    });
    if (problems.isNotEmpty) return;
    final l10n = context.l10n;
    ServiceItem? saved;
    List<MovedValue>? moved;
    // #3552 — one write, from the services screen and from the setup guide's step alike.
    final refused = await guardSave(
      domain: 'money',
      message: 'service save failed',
      action: () async => saved = await _save(draft),
      problem: (error) {
        if (error case ServiceChangedMeanwhile(:final values) when values.isNotEmpty) {
          moved = values;
          return '';
        }
        return guardedFailureText(l10n, error, otherwise: l10n.servicesSaveFailed);
      },
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _refused = moved == null ? refused : null;
    });
    if (moved case final values?) _moved.refused(values);
    if (refused == null) Navigator.of(context).pop(saved);
  }

  /// Sends [draft]: a new service, or what it makes different of the one the form was opened with.
  Future<ServiceItem> _save(ServiceDraft draft) {
    final saver = ref.read(saveServiceProvider);
    final (told, left) = (_moved.told, _held.leftAlone(_moved));
    if (widget.goods) return saver.changeBesideGoods(widget.service!, draft, told: told, left: left);
    return saver.save(
      widget.workspaceId,
      draft,
      seen: widget.service,
      told: told,
      left: left,
      requestId: _intent.idFor('${[draft.name, draft.priceCents, draft.vatRateId, draft.supplyClass, draft.details.toRow()]}'),
    );
  }

  /// The words of the note about [value].
  MovedValueWords _movedWords(MovedValue value) => serviceMovedValueWords(
    context.l10n,
    appFormatOf(context),
    value,
    seen: widget.service!,
    rates: ref.read(vatRatesProvider).settled ?? const [], // empty-ok: a rate not read is said by the server's label
    currency: ref.read(spaceCurrencyProvider),
  );

  /// The VAT rate, as read: a failed read is said, with Try again, and
  /// nothing can be saved without it; never a missing field.
  Widget _vat(AsyncValue<List<VatRate>> rates) => switch (rates) {
    AsyncData(:final value) => VatRateField(
      key: const ValueKey('services-vat-rate-field'),
      rates: value,
      value: _held.vatRateId,
      onChanged: (id) => _held.change(vatRateId: id),
    ),
    AsyncError(:final error) => ReadFailureBanner(
      key: const ValueKey('services-vat-rates-failed'),
      error: error,
      onRetry: () => ref.invalidate(vatRatesProvider),
    ),
    _ => const LinearProgressIndicator(),
  };

  /// What the service is beside its own words: how it is sold and offered, what the public page says, its tax and whether
  /// it is active.
  List<Widget> _settings(
    AppLocalizations l10n,
    Set<WorkspaceFeature> features,
    AsyncValue<List<VatRate>> rates,
    ServiceOffer? first,
  ) {
    final goods = widget.goods;
    return [
      if (!goods)
        ServiceSaleUnitField(
          key: const ValueKey('services-sale-unit-field'),
          workspaceId: widget.workspaceId,
          serviceId: widget.service?.id,
          picked: widget.saleUnit,
        ),
      if (!goods && features.contains(WorkspaceFeature.sessions))
        MovedValuePlace(
          columns: serviceSessionColumns,
          child: ServiceSessionFields(
            key: const ValueKey('services-session-fields'),
            draft: _held.session,
            workspaceId: widget.workspaceId,
            capacityProblem: _problems.contains(ServiceProblem.usualCapacity),
            // #3641 -- the business kind's way of offering a session comes first
            first: first,
            appointmentTimes: features.contains(WorkspaceFeature.sessionAppointments),
            joinModes: features.contains(WorkspaceFeature.sessionRequests),
            timesProblem: _problems.contains(ServiceProblem.appointmentTimes),
            depositUnavailableIn: _depositUnavailableIn(context),
          ),
        ),
      if (features.contains(WorkspaceFeature.promotions))
        MovedValuePlace(
          columns: servicePromotionColumns,
          child: ServicePromotionFields(
            key: const ValueKey('services-promotion-fields'),
            draft: _held.promotion,
            priceProblem: _problems.contains(ServiceProblem.promotionPrice),
            datesProblem: _problems.contains(ServiceProblem.promotionDates),
          ),
        ),
      MovedValuePlace(
        columns: const {'is_public'},
        child: AppSwitchRow(
          key: const ValueKey('services-public'),
          title: l10n.servicesPublic,
          value: _held.isPublic,
          onChanged: (v) => _held.change(isPublic: v),
        ),
      ),
      // #2833 -- what the public price is compared by, while the service is public
      if (_held.isPublic)
        MovedValuePlace(
          columns: serviceOfferTermsColumns,
          child: ServiceOfferTermsFields(
            key: const ValueKey('services-offer-terms'),
            draft: _held.terms,
            feesProblem: _problems.contains(ServiceProblem.offerTerms),
          ),
        ),
      if (!goods) ...[
        const FormGap(),
        // The price stays what the member pays; the rate only decides
        // how much of it is tax.
        MovedValuePlace(columns: const {'vat_rate_id'}, child: _vat(rates)),
        // #2354 — the place of supply: a desk is taxed where it stands.
        const FormGap(),
        MovedValuePlace(
          columns: const {'supply_class'},
          child: SupplyClassMore(
            key: const ValueKey('services-supply-more'),
            value: _held.supplyClass,
            onChanged: (supply) => _held.change(supplyClass: supply),
          ),
        ),
      ],
      if (widget.service != null)
        MovedValuePlace(
          columns: const {'active'},
          child: AppSwitchRow(
            key: const ValueKey('services-active'),
            title: l10n.servicesActive,
            value: _held.active,
            onChanged: (v) => _held.change(active: v),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final goods = widget.goods;
    final rates = ref.watch(vatRatesProvider);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final first = ServiceOffer.of(ref.watch(kindFirstSessionOfferProvider(widget.workspaceId)));
    // a new service is proposed as its kind of business offers most; the kind may be read after the sheet opened
    if (widget.service == null && features.contains(WorkspaceFeature.sessions)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _held.session.propose(first);
      });
    }
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  goods
                      ? widget.service!.name
                      : widget.service == null
                      ? l10n.servicesNew
                      : l10n.servicesEdit,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              HelpDot(l10n.servicesTitle, anchor: HelpAnchor.serviceOverview),
            ],
          ),
          if (goods) Text(l10n.stockItemFormServiceSettings, style: Theme.of(context).textTheme.bodySmall),
          const FormGap(),
          Flexible(
            child: SingleChildScrollView(
              // the scroll bar has this room beside the fields, and the label of the first field the room above it
              padding: const EdgeInsets.only(top: AppSpacing.sm, right: AppSpacing.md),
              child: MovedValuesScope(
                values: _moved,
                words: _movedWords,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!goods)
                      ServiceOwnWordsFields(
                        name: _held.name,
                        price: _held.price,
                        description: _held.description,
                        duration: _held.duration,
                        problems: _problems,
                        isNew: widget.service == null,
                      ),
                    MovedValuePlace(
                      columns: const {'category_id'},
                      child: ServiceCategoryField(
                        key: const ValueKey('services-category-field'),
                        workspaceId: widget.workspaceId,
                        held: widget.service,
                        category: _held.category,
                      ),
                    ),
                    ..._settings(l10n, features, rates, first),
                  ],
                ),
              ),
            ),
          ),
          const FormGap(),
          if (_refused case final refused?) ...[
            Semantics(
              liveRegion: true,
              child: InlineBanner(key: const ValueKey('services-refused'), icon: Icons.error_outline, text: refused),
            ),
            const FormGap(),
          ],
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: AppSpacing.sm,
            overflowSpacing: AppSpacing.sm,
            children: [
              TextButton(
                key: const ValueKey('services-cancel'),
                onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                key: const ValueKey('services-save'),
                // Saved only with the VAT rates read, where they are asked.
                onPressed: !_saving && (goods || rates.hasValue) ? _submit : null,
                child: Text(l10n.commonSave),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
