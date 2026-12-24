// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #123/#3552 — the one service editor, opened from the services screen and
// from the setup guide's services step: name, price, VAT rate and place of
// supply, and what the service says about itself — a description, how long
// it takes, its category (the workspace's existing categories proposed) and
// whether it is shown on the public page.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show newRequestId;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/save_service.dart';
import '../../domain/service_item.dart';
import '../../providers/bank_statement_providers.dart'
    show WorkspaceFeature, currentWorkspaceProvider, enabledFeaturesSyncProvider, kindFirstSessionOfferProvider,
        readyWorkspaceContextProvider;
import '../../providers/credit_providers.dart' show spaceChargesVatProvider, spaceCurrencyProvider;
import '../../providers/goods_form_provider.dart';
import '../../providers/money_providers.dart';
import '../../providers/service_sale_unit_provider.dart';
import '../vat_price_label.dart';
import 'line_unit_picker.dart' show LineUnitPicker;
import 'service_category_picker.dart';
import 'service_offer_terms_fields.dart';
import 'service_promotion_fields.dart';
import 'service_session_fields.dart';
import 'vat_rate_field.dart';

/// Opens and saves the service editor.
abstract final class ServiceEditor {
  /// Edits [service], or creates one when it is null, in the current
  /// workspace; its category is picked among the business's own (#4529).
  /// Answers the id of what was saved; null when the sheet was left or refused.
  /// A service whose stock is kept is changed in the form for goods; [asService] opens this editor all the same, for
  /// what only it asks.
  static Future<String?> open(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    ServiceItem? service,
    bool asService = false,
  }) async {
    final goods = service != null && service.stockable && !asService ? ref.read(goodsFormOpenerProvider) : null;
    if (goods != null) {
      String? saved;
      final changed = await goods(
        context,
        ref,
        workspaceId: workspaceId,
        serviceId: service!.id,
        onServiceSettings: () async => saved = await open(context, ref, workspaceId: workspaceId, service: service, asService: true),
      );
      return changed ? service.id : saved;
    }
    final l10n = context.l10n;
    // #4376 — one request id per sheet: a retry of the same save is the same request.
    final requestId = newRequestId();
    // #4546 -- the sale unit picked in the sheet; null while it is left as read
    final saleUnit = ValueNotifier<String?>(null);
    // #3614 — a standard task: a side panel beside the table at the desk.
    final draft = await showTask<ServiceDraft>(
      context,
      size: TaskSize.standard,
      builder: (context) => _ServiceSheet(
        service: service,
        workspaceId: workspaceId,
        saleUnit: saleUnit,
      ),
    );
    final picked = saleUnit.value;
    saleUnit.dispose();
    if (draft == null || !context.mounted) return null;
    ServiceItem? saved;
    // #3552 — one write, from here and from the setup guide's step alike.
    if (!await runGuarded(
      context,
      domain: 'money',
      message: 'service save failed',
      requestId: requestId,
      errorText: l10n.servicesSaveFailed,
      action: () async => saved = await ref
          .read(saveServiceProvider)
          .save(workspaceId, draft, serviceId: service?.id, requestId: requestId),
    )) {
      return null;
    }
    final saver = ref.read(serviceSaleUnitSaverProvider);
    final id = service?.id;
    if (picked != null && saver != null && id != null) {
      if (!context.mounted) return saved?.id;
      await runGuarded(
        context,
        domain: 'money',
        message: 'service sale unit save failed',
        errorText: l10n.servicesSaveFailed,
        action: () => saver(workspaceId: workspaceId, serviceId: id, unit: picked),
      );
    }
    await savedTo(ref, const ['services']);
    return saved?.id;
  }
}

/// The duration typed into the field: null when blank, else the minutes;
/// [isMinutes] is false when it is not a whole number (its range is the
/// domain's: serviceProblems).
({int? minutes, bool isMinutes}) _parseDuration(String text) {
  final t = text.trim();
  if (t.isEmpty) return (minutes: null, isMinutes: true);
  final n = int.tryParse(t);
  return (minutes: n, isMinutes: n != null);
}

class _ServiceSheet extends ConsumerStatefulWidget {
  const _ServiceSheet({this.service, required this.workspaceId, required this.saleUnit});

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

  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _description;
  late final TextEditingController _duration;
  late final ValueNotifier<({String id, String label})> _category;
  late bool _active;
  late bool _public;
  late String _vatRateId;
  late SupplyClass _supplyClass;
  // #3630 -- how it is offered as a session, while the sessions are on
  late final ServiceSessionDraft _sessionDraft;
  // #4681 -- its promotion, while the promotions are on
  late final ServicePromotionDraft _promotionDraft;
  late final ServiceOfferTermsDraft _termsDraft; // #2833
  /// #3552 — each problem under its own field.
  Set<ServiceProblem> _problems = const {};

  @override
  void initState() {
    super.initState();
    final service = widget.service;
    _name = TextEditingController(text: service?.name ?? '');
    _price = TextEditingController(
      text: service == null ? '' : centsToMajor(service.priceCents),
    );
    _description = TextEditingController(text: service?.description ?? '');
    _duration = TextEditingController(
      text: service?.durationMinutes?.toString() ?? '',
    );
    _category = ValueNotifier((id: service?.categoryId ?? '', label: service?.category ?? ''));
    _active = service?.active ?? true;
    _public = service?.isPublic ?? false;
    _vatRateId = service?.vatRateId ?? '';
    // #3864 — a new service starts from the business's own switches.
    _supplyClass = service?.supplyClass ?? newServiceSupplyClassIn(ref);
    _sessionDraft = ServiceSessionDraft(service?.session ?? ServiceSessionFacts.none);
    final promotion = service?.promotion ?? ItemPromotion.none;
    _promotionDraft = ServicePromotionDraft(
      promotion,
      priceText: promotion.priceCents == null ? '' : centsToMajor(promotion.priceCents!),
    );
    final terms = service?.offerTerms ?? ServiceOfferTerms.none;
    _termsDraft = ServiceOfferTermsDraft(
      terms,
      feesText: terms.feesCents == null ? '' : centsToMajor(terms.feesCents!),
    );
  }

  bool get _promotionsOn => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.promotions);

  bool get _sessionsOn => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions);

  /// What the sheet says of the session columns; null while the sessions are off (the row keeps its own).
  ServiceSessionFacts? get _session => _sessionsOn ? _sessionDraft.facts : null;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
    _duration.dispose();
    _category.dispose();
    _sessionDraft.dispose();
    _promotionDraft.dispose();
    _termsDraft.dispose();
    super.dispose();
  }

  void _submit() {
    final duration = _parseDuration(_duration.text);
    // #4681 -- null while the promotions are off: the row keeps its own
    final promotion = _promotionsOn ? _promotionDraft.promotion(appFormatOf(context)) : null;
    final terms = _termsDraft.terms(appFormatOf(context));
    final draft = ServiceDraft(
      name: _name.text,
      priceCents: _price.text.trim().isEmpty
          ? null
          : appFormatOf(context).parseMinor(_price.text),
      active: _active,
      vatRateId: _vatRateId,
      supplyClass: _supplyClass,
      durationIsMinutes: duration.isMinutes,
      details: ServiceDetails(
        description: _description.text,
        durationMinutes: duration.minutes,
        category: _category.value.label,
        categoryId: _category.value.id,
        isPublic: _public,
        // #2833 -- kept as they were when a number typed is not one (the problem is shown, nothing is sent)
        offerTerms: terms ?? widget.service?.offerTerms ?? ServiceOfferTerms.none,
      ),
      session: _session,
      promotion: promotion,
      promotionIsPrice: !_promotionsOn || promotion != null,
      offerTermsAreNumbers: terms != null,
    );
    final problems = serviceProblems(draft);
    setState(() => _problems = problems);
    if (problems.isEmpty) Navigator.of(context).pop(draft);
  }

  /// The VAT rate, as read: a failed read is said, with Try again, and
  /// nothing can be saved without it; never a missing field.
  Widget _vat(AsyncValue<List<VatRate>> rates) => switch (rates) {
    AsyncData(:final value) => VatRateField(
      key: const ValueKey('services-vat-rate-field'),
      rates: value,
      value: _vatRateId,
      onChanged: (id) => setState(() => _vatRateId = id),
    ),
    AsyncError(:final error) => ReadFailureBanner(
      key: const ValueKey('services-vat-rates-failed'),
      error: error,
      onRetry: () => ref.invalidate(vatRatesProvider),
    ),
    _ => const LinearProgressIndicator(),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rates = ref.watch(vatRatesProvider);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  widget.service == null
                      ? (l10n.servicesNew)
                      : (l10n.servicesEdit),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                HelpDot(l10n.servicesTitle, anchor: HelpAnchor.serviceOverview),
              ],
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('services-name'),
              controller: _name,
              label: l10n.servicesName,
              error: _problems.contains(ServiceProblem.name)
                  ? l10n.fieldProblemRequired
                  : null,
              autofocus: widget.service == null,
              maxLength: ServiceLimits.nameMaxLength,
            ),
            AppAmountField(
              key: const ValueKey('services-price'),
              controller: _price,
              label: l10n.servicesPrice,
              error: _problems.contains(ServiceProblem.price)
                  ? l10n.fieldProblemNotANumber
                  : null,
              // The business's own currency, named as the package form names it; nothing stands there while it is unread.
              currency: ref.watch(spaceCurrencyProvider) ?? '',
              allowNegative: false,
              // #537 — kill the net-or-gross ambiguity at the input.
              helper: priceVatHint(l10n, chargesVat: ref.watch(spaceChargesVatProvider)),
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('services-description'),
              controller: _description,
              label: l10n.servicesDescription,
              maxLines: 3,
              maxLength: ServiceLimits.descriptionMaxLength,
            ),
            AppTextField(
              key: const ValueKey('services-duration'),
              controller: _duration,
              label: l10n.servicesDuration,
              helper: l10n.servicesDurationHint,
              error: _problems.contains(ServiceProblem.duration)
                  ? l10n.servicesDurationRange(
                      '${ServiceLimits.minMinutes}',
                      '${ServiceLimits.maxMinutes}',
                    )
                  : _problems.contains(ServiceProblem.offeredWithoutDuration)
                  ? l10n.servicesOfferedNeedsDuration
                  : null,
              keyboardType: TextInputType.number,
            ),
            const FormGap(),
            _CategoryField(
              key: const ValueKey('services-category-field'),
              workspaceId: widget.workspaceId,
              held: widget.service,
              category: _category,
            ),
            if (widget.service != null)
              _SaleUnitField(
                key: const ValueKey('services-sale-unit-field'),
                workspaceId: widget.workspaceId,
                serviceId: widget.service!.id,
                picked: widget.saleUnit,
              ),
            if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions))
              ServiceSessionFields(
                key: const ValueKey('services-session-fields'),
                draft: _sessionDraft,
                capacityProblem: _problems.contains(ServiceProblem.usualCapacity),
                // #3641 -- the business kind's way of offering a session comes first
                first: ServiceOffer.of(ref.watch(kindFirstSessionOfferProvider(widget.workspaceId))),
                appointmentTimes: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments),
                joinModes: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionRequests),
                timesProblem: _problems.contains(ServiceProblem.appointmentTimes),
                depositUnavailableIn: _depositUnavailableIn(context),
              ),
            if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.promotions))
              ServicePromotionFields(
                key: const ValueKey('services-promotion-fields'),
                draft: _promotionDraft,
                priceProblem: _problems.contains(ServiceProblem.promotionPrice),
                datesProblem: _problems.contains(ServiceProblem.promotionDates),
              ),
            AppSwitchRow(
              key: const ValueKey('services-public'),
              title: l10n.servicesPublic,
              value: _public,
              onChanged: (v) => setState(() => _public = v),
            ),
            // #2833 -- what the public price is compared by, while the service is public
            if (_public)
              ServiceOfferTermsFields(
                key: const ValueKey('services-offer-terms'),
                draft: _termsDraft,
                feesProblem: _problems.contains(ServiceProblem.offerTerms),
              ),
            // The price stays what the member pays; the rate only decides
            // how much of it is tax.
            _vat(rates),
            // #2354 — the place of supply: a desk is taxed where it stands.
            const FormGap(),
            SupplyClassField(
              key: const ValueKey('services-supply-class-field'),
              value: _supplyClass,
              onChanged: (supply) => setState(() => _supplyClass = supply),
            ),
            if (widget.service != null)
              AppSwitchRow(
                key: const ValueKey('services-active'),
                title: l10n.servicesActive,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            const FormGap(),
            FilledButton(
              key: const ValueKey('services-save'),
              // Saved only with the VAT rates read.
              onPressed: rates.hasValue ? _submit : null,
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    );
  }
}

/// #4529 -- the category, picked among the business's own: the active ones, none, and the one the service already holds when it has
/// been retired since (it stays, marked, and is not offered to another service).
class _CategoryField extends StatelessWidget {
  const _CategoryField({super.key, required this.workspaceId, required this.held, required this.category});

  final String workspaceId;
  final ServiceItem? held;
  final ValueNotifier<({String id, String label})> category;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: category,
    builder: (context, current, _) => ServiceCategoryPicker(
      dropdownKey: const ValueKey('services-category'),
      workspaceId: workspaceId,
      value: current.id,
      held: held?.categoryId,
      noneLabel: context.l10n.servicesCategoryNone,
      onChanged: (c) => category.value = (id: c?.id ?? '', label: c?.label ?? ''),
    ),
  );
}

/// #4546 -- the unit the service is sold in, its own value; shown for a service already kept, where the composition root wires it.
class _SaleUnitField extends ConsumerWidget {
  const _SaleUnitField({super.key, required this.workspaceId, required this.serviceId, required this.picked});

  final String workspaceId;
  final String serviceId;
  final ValueNotifier<String?> picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(serviceSaleUnitSaverProvider) == null) return const SizedBox.shrink();
    final held = ref.watch(serviceSaleUnitProvider((workspaceId: workspaceId, serviceId: serviceId))).value ?? ''; // empty-ok: only the start of a picker; an unread unit shows none
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: ValueListenableBuilder<String?>(
        valueListenable: picked,
        builder: (context, value, _) => LineUnitPicker(
          key: const ValueKey('services-sale-unit'),
          workspaceId: workspaceId,
          value: value ?? held,
          label: context.l10n.servicesSaleUnit,
          onChanged: (code) => picked.value = code,
        ),
      ),
    );
  }
}
