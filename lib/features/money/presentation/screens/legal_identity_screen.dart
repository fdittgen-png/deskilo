// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/form_scroll.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/presentation/member_customer_capacity.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/jurisdiction/installed_vat_filings.dart';
import '../../application/save_legal_identity.dart' show LegalIdentityRequest;
import '../../domain/address_window.dart';
import '../../domain/vat_rates_in_force.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart' show watchWorkspaceTaxReference, workspaceTaxReference;
import '../widgets/address_window_field.dart';
import '../widgets/book_profile_sheet.dart';
import '../widgets/canada_tax_fields.dart';
import '../widgets/einvoice_identity_fields.dart';
import '../widgets/legal_identity_sections.dart';
import '../widgets/swiss_letting_fields.dart';
import '../widgets/uk_land_taxation_fields.dart';
import '../widgets/vat_declaration_period_field.dart';
import '../widgets/vat_tax_point_field.dart';

/// The workspace's LEGAL IDENTITY (0069) — owner-only, and the reason the
/// e-invoice export can be valid at all.
///
/// EN 16931 has no default for any of this: BR-CO-26 wants an identifier,
/// and which one depends on the VAT regime (BR-O-02 forbids the VAT id
/// outside the scope of VAT; BR-E-02 requires it when exempt). So the
/// screen asks for the regime first and then only for the field that
/// regime actually needs.
class LegalIdentityScreen extends ConsumerStatefulWidget {
  const LegalIdentityScreen({super.key});

  @override
  ConsumerState<LegalIdentityScreen> createState() =>
      _LegalIdentityScreenState();
}

/// #4646 -- the three facts of the business a Save reads beside the fields.
typedef _Business = ({String id, String countryCode, String currencyCode});

class _LegalIdentityScreenState extends ConsumerState<LegalIdentityScreen> {
  final _vatId = TextEditingController();
  final _legalId = TextEditingController();
  final _reason = TextEditingController();
  final _street = TextEditingController();
  final _city = TextEditingController();
  final _postalCode = TextEditingController();
  final _vatAccount = TextEditingController();
  // #480 — the legal invoice mentions, one controller per printed line.
  final _mentions = LegalMentionControllers();
  final _einvoice = EInvoiceIdentityForm(); // #2358
  final _landTax = UkLandTaxationForm(); // #2359
  // #484 — '' = company/business, 'association' = non-profit.
  String _sellerKind = '';
  String _customerCapacity = '';
  VatRegime _regime = VatRegime.notSubject;
  // #895 — intra-EU B2B supplies are reverse-charged unless a workspace
  // that never invoices businesses abroad turns it off.
  bool _reverseCharge = true;
  // #896/#2355 — when the tax falls due: the country's legal default, or an
  // option its law allows (France's débits, a cash scheme elsewhere). Saving
  // the screen records the choice, so a space that never chose stops being one.
  VatTaxPointOption _taxPoint = VatTaxPointOption.standard;
  // Loaded before the workspace's tax context was ready: the country's
  // default is stated once it is, unless the owner chose meanwhile.
  bool _taxPointPending = false;
  // #2357 — how often the return is filed; null until the owner chooses.
  VatDeclarationPeriod? _declarationPeriod;

  /// The envelope window the person chose here (a null window follows the
  /// country); null until they choose: the stored one is shown and kept.
  ({AddressWindow? window})? _window;
  bool _loaded = false;
  bool _saving = false;

  /// #4646 -- every keystroke of the page's fields; a switch or a choice rebuilds the page itself.
  late final Listenable _changes = Listenable.merge([_vatId, _legalId, _reason, _street, _city, _postalCode,
      _vatAccount, _mentions.changes, _einvoice.changes, _landTax.changes]);

  @override
  void dispose() {
    _vatId.dispose();
    _legalId.dispose();
    _reason.dispose();
    _street.dispose();
    _city.dispose();
    _postalCode.dispose();
    _vatAccount.dispose();
    _mentions.dispose();
    _einvoice.dispose();
    _landTax.dispose();
    super.dispose();
  }

  /// What a Save sends: the fields as they are now, with [window] for the envelope.
  LegalIdentityRequest _request(_Business workspace, AddressWindow? window) => (

        workspaceId: workspace.id,
        vatRegime: vatRegimeWire(_regime),
        // #4656 -- only the identifier the regime shows: one typed before the regime changed is not sent
        vatId: _regime.requiresVatId ? _vatId.text : '',
        legalId: _legalIdShown(workspace.countryCode) ? _legalId.text : '',
        taxExemptionReason: _reason.text,
        street: _street.text,
        city: _city.text,
        postalCode: _postalCode.text,
        vatAccount: _vatAccount.text,
        invoiceLegal: _landTax.applyTo(_einvoice.applyTo(_mentions.form.applyTo(InvoiceLegal(
          sellerKind: _sellerKind,
          customerCapacity: _customerCapacity,
          registration: _mentions.registration.text,
          paymentTerms: _mentions.paymentTerms.text,
          latePenalty: _mentions.latePenalty.text,
          recoveryIndemnity: _mentions.recovery.text,
          escompte: _mentions.escompte.text,
          insurance: _mentions.insurance.text,
          specialMentions: _mentions.special.text,
          reverseChargeOptIn: _reverseCharge,
          vatTaxPoint: _taxPoint,
          declarationPeriod: _declarationPeriod,
        ), workspace.currencyCode))).toJson(),
        addressWindow: window,
      );

  /// #4646 -- the fields as one text: Save is offered, and leaving asks, only while it differs from [_stored].
  String _signature(_Business workspace) {
    final r = _request(workspace, _window?.window);
    return jsonEncode([r.vatRegime, r.vatId, r.legalId, r.taxExemptionReason, r.street, r.city, r.postalCode,
        r.vatAccount, r.invoiceLegal, '$_window'], toEncodable: (o) => '$o');
  }

  String? _stored;

  /// #4656 -- the e-invoice block, brought on screen when it refuses a save.
  final _einvoiceAt = GlobalKey();

  /// The registration number is asked where the regime takes no VAT number, and in Canada beside it as the QST number.
  bool _legalIdShown(String country) =>
      !_regime.requiresVatId ||
      (_regime == VatRegime.vatRegistered &&
          (vatFilingOf(country)?.legalIdentityFields ?? const <String>{}).contains('canadaTax'));

  bool get _dirty => switch ((ref.read(currentWorkspaceProvider).value, _stored)) {
    (final workspace?, final stored?) => _signature((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode)) != stored,
    _ => false,
  };

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    // both checked, so each field shows its own problem; the first is brought on screen and said (#4656)
    final region = _einvoice.regionAccepted(workspace.countryCode, l10n);
    final address = _einvoice.addressAccepted(l10n);
    if (!region || !address) {
      if (_einvoiceAt.currentContext case final at?) unawaited(Scrollable.ensureVisible(at, alignment: 0.1));
      if (_einvoice.regionError.value ?? _einvoice.addressError.value case final problem?) AppSnack.error(context, problem);
      return;
    }
    setState(() => _saving = true);
    final layout = ref.read(invoicePdfTemplateProvider).value;
    final saved = await runGuarded(
      context,
      domain: 'money',
      message: 'legal identity save failed',
      errorText: l10n.workspaceGenericError,
      // The ORDER is the decision and it lives in the command (#1449):
      // the template first, because a stray window is cosmetic and a
      // stray identity is an invoice that contradicts itself.
      action: () => ref.read(legalIdentityProvider).save(
            _request((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode), _window == null ? layout?.addressWindow : _window!.window),
            currentTemplate: layout,
          ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    _stored = _signature((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode));
    ref..invalidate(myWorkspacesProvider)..invalidate(invoicePdfTemplateProvider);
    if (!mounted) return;
    AppSnack.success(
      context,
      l10n.legalIdentitySaved,
    );
  }

  /// The saved identity into the fields, once: later builds keep what the
  /// owner is typing.
  void _load() {
    final workspace = ref.read(currentWorkspaceProvider).value!;
      _loaded = true;
      _regime = vatRegimeFromWire(workspace.vatRegime);
      _vatId.text = workspace.vatId;
      _legalId.text = workspace.legalId;
      _reason.text = workspace.taxExemptionReason;
      // The structured street starts from the free-text address so the
      // owner completes rather than retypes.
      _street.text =
          workspace.street.isNotEmpty ? workspace.street : workspace.address;
      _city.text = workspace.city;
      _postalCode.text = workspace.postalCode;
      _vatAccount.text = workspace.vatAccount;
      final legal = InvoiceLegal.fromJson(workspace.invoiceLegal);
      _sellerKind = legal.sellerKind;
      _customerCapacity = legal.customerCapacity;
      _reverseCharge = legal.reverseCharge;
      final reference = workspaceTaxReference(ref);
      _taxPointPending = reference == null;
      _taxPoint = reference == null
          ? (legal.vatTaxPoint ?? VatTaxPointOption.standard)
          : vatTaxPointPolicy(workspace.countryCode, reference: reference)
              .effective(legal.vatTaxPoint);
      _declarationPeriod = legal.declarationPeriod;
      _mentions.load(legal);
      _einvoice.load(legal);
      _landTax.load(legal);
  }

  Widget _regimeRow(AppLocalizations l10n) =>
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<VatRegime>(
                key: const ValueKey('legal-identity-regime'),
                isExpanded: true, // #1869 C: overflowed a phone
                initialValue: _regime,
                items: [
                  DropdownMenuItem(
                    value: VatRegime.notSubject,
                    child: Text(
                      l10n.legalIdentityRegimeNotSubject,
                    ),
                  ),
                  DropdownMenuItem(
                    value: VatRegime.exempt,
                    child: Text(
                      l10n.legalIdentityRegimeExempt,
                    ),
                  ),
                  DropdownMenuItem(
                    value: VatRegime.vatRegistered,
                    child: Text(
                      l10n.legalIdentityRegimeVatRegistered,
                    ),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _regime = value ?? _regime),
                decoration: InputDecoration(
                  labelText: l10n.legalIdentityRegime,
                  helperMaxLines: 3,
                  helperText: l10n.legalIdentityRegimeHint,
                ),
              ),
            ),
            HelpDot(
              l10n.helpTopicVat,
              anchor: HelpAnchor.moneyVatRegime,
            ),
          ]);

  /// What a VAT-registered space adds: the rates are a link, a warning only without a rate (#3680: of rates read).
  List<Widget> _vatFields(AppLocalizations l10n) {
    if (readsStandIn(ref, [vatRatesProvider]) case final s?) return [s];
    final rates = ref.watch(vatRatesProvider).requireValue.inForce; // #4658 only a rate in force is a rate
    return [
          // Only a VAT-charging workspace without a rate is in trouble — the rest is a link.
          // #895 — the customer's tax, across the border.
          if (_regime == VatRegime.vatRegistered)
            SwitchListTile(
              key: const ValueKey('legal-identity-reverse-charge'),
              contentPadding: EdgeInsets.zero,
              value: _reverseCharge,
              title: Text(l10n.reverseChargeTitle),
              subtitle: Text(l10n.reverseChargeSubtitle),
              onChanged: (v) => setState(() => _reverseCharge = v),
            ),
          // #896/#2355 — when the tax falls due, as the country allows.
          if (_regime == VatRegime.vatRegistered)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: VatTaxPointField(
                key: const ValueKey('legal-identity-tax-point'),
                country:
                    ref.watch(currentWorkspaceProvider).value?.countryCode ??
                        '',
                value: _taxPoint,
                onChanged: (v) => setState(() {
                  _taxPointPending = false;
                  _taxPoint = v;
                }),
              ),
            ),
          // #2357 — how often the return is filed.
          if (_regime == VatRegime.vatRegistered &&
              ref.watch(enabledFeaturesSyncProvider)
                  .contains(WorkspaceFeature.vatDeclarations))
            VatDeclarationPeriodField(
              key: const ValueKey('legal-identity-period-field'),
              value: _declarationPeriod ?? VatDeclarationPeriod.fallback,
              onChanged: (v) => setState(() => _declarationPeriod = v),
            ),
          // #919 — an ASSOCIATION that charges no VAT is out of the
          // SCOPE of it, not exempt within the scope. The two look
          // interchangeable on this screen and are not: 'exempt' demands
          // a seller VAT identifier (BR-E-02) that a non-profit does not
          // have, so its e-invoice is refused by the validator with a
          // message about a missing number nobody can supply. Out of
          // scope, BR-O-02 forbids that number and the registration one
          // identifies the seller instead — which the association has.
          if (InvoiceLegal.isAssociationKind(_sellerKind) && _regime == VatRegime.exempt)
            InlineBanner(
              key: const ValueKey('legal-identity-association-regime'),
              icon: Icons.info_outline,
              text: l10n.legalIdentityAssociationRegime,
            ),
          if (_regime == VatRegime.vatRegistered && rates.isEmpty)
            InlineBanner(
              key: const ValueKey('legal-identity-vat-warning'),
              icon: Icons.warning_amber_outlined,
              text: l10n.legalIdentityVatWarning,
            ),
          if (_regime == VatRegime.vatRegistered &&
              ref
                  .watch(enabledFeaturesSyncProvider)
                  .contains(WorkspaceFeature.vatManagement))
          ListTile(
            key: const ValueKey('legal-identity-vat-rates'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.percent),
            title: HelpDotTitle(
              l10n.vatRatesTile,
              l10n.helpTopicVat,
              anchor: HelpAnchor.moneyVatRates,
            ),
            subtitle: rates.isEmpty
                ? Text(l10n.vatEmpty)
                : Text(rates
                    .map((rate) => '${rate.label} (${appFormatOf(context).ratePercent(rate.percent)})')
                    .join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.vat),
          ),
          // #1869 — who keeps the official books, per issuer.
          if (ref
              .watch(enabledFeaturesSyncProvider)
              .contains(WorkspaceFeature.accountingBook))
            const BookProfileSection(),
          if (_regime == VatRegime.vatRegistered)
            TextField(
              key: const ValueKey('legal-identity-vat-account'),
              controller: _vatAccount,
              decoration: InputDecoration(
                labelText: l10n.vatAccountField,
                helperMaxLines: 3,
                helperText: l10n.vatAccountHint,
                suffixIcon: HelpDot(
                  l10n.helpTopicVat,
                  anchor: HelpAnchor.moneyVatAccount,
                ),
              ),
            ),
    ];
  }

  List<Widget> _identifierFields(AppLocalizations l10n) => [
          // Only the identifier the declared regime needs — the other one
          // would make the document invalid, not merely redundant.
          if (_regime.requiresVatId)
            TextField(
              key: const ValueKey('legal-identity-vat-id'),
              controller: _vatId,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: l10n.legalIdentityVatId,
                suffixIcon: HelpDot(
                  l10n.helpTopicVat,
                  anchor: HelpAnchor.moneyVatNumber,
                ),
              ),
            )
          else
            TextField(
              key: const ValueKey('legal-identity-legal-id'),
              controller: _legalId,
              decoration: InputDecoration(
                labelText: l10n.legalIdentityLegalId,
                suffixIcon:
                    HelpDot(
                      l10n.helpTopicLegalIdentity,
                      anchor: HelpAnchor.legalLegalId,
                    ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey('legal-identity-reason'),
            controller: _reason,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: l10n.legalIdentityExemptionReason,
              helperMaxLines: 4,
              helperText: InvoiceLegal.isAssociationKind(_sellerKind)
                  ? (l10n.invoiceLegalAssociationReasonHint)
                  : null,
              suffixIcon: HelpDot(
                l10n.helpTopicVat,
                anchor: HelpAnchor.moneyVatExemptionReason,
              ),
            ),
          ),
      ];

  /// The fields only one country's law asks for, then the e-invoice
  /// identity and the address window where their features are on.
  List<Widget> _countryFields() {
    final country = ref.watch(currentWorkspaceProvider).value?.countryCode;
    final own = _regime == VatRegime.vatRegistered ? vatFilingOf(country)?.legalIdentityFields ?? const <String>{} : const <String>{};
    return [
          // #2359 — the UK treats land as exempt unless the owner opted to tax.
          if (own.contains('ukLandTax'))
            UkLandTaxationFields(key: const ValueKey('legal-identity-land-tax'), form: _landTax),
          // #2360 — Switzerland: a package is taxed, bare rooms are exempt unless opted.
          if (own.contains('swissLetting'))
            SwissLettingFields(key: const ValueKey('legal-identity-letting'), form: _landTax),
          // #2361 — Canada: the QST number beside the GST/HST number, the quick method.
          if (own.contains('canadaTax'))
            CanadaTaxFields(
              key: const ValueKey('legal-identity-canada'),
              form: _landTax,
              qstNumber: _legalId,
            ),
          if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicing))
            KeyedSubtree(
              key: _einvoiceAt,
              child: EInvoiceIdentityFields(key: const ValueKey('legal-identity-einvoice'), form: _einvoice, country: country ?? ''),
            ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4649 -- loading, a failed read with Try again, and no business are three pictures, never one spinner
    final standIn = readsStandIn(ref, [currentWorkspaceProvider]);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (standIn != null || workspace == null) {
      return Scaffold(
        appBar: pageBar(context,
          title: l10n.legalIdentityTitle,
        ),
        body: standIn ?? const SizedBox.shrink(),
      );
    }
    if (!_loaded) _load();
    final reference = watchWorkspaceTaxReference(ref);
    if (reference != null && _taxPointPending) {
      _taxPointPending = false;
      _stored = null; // the country's default is stated: what is stored is read again below
      _taxPoint = vatTaxPointPolicy(workspace.countryCode, reference: reference)
          .effective(InvoiceLegal.fromJson(workspace.invoiceLegal).vatTaxPoint);
    }
    _stored ??= _signature((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode));

    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      refreshOn: _changes,
      route: Routes.legalIdentity,
      child: Scaffold(
      appBar: pageBar(context,
        title: l10n.legalIdentityTitle,
      ),
      body: FormScroll(
        padding: AppSpacing.gutterAll,
        children: [
          Text(
            l10n.legalIdentityIntro,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _regimeRow(l10n),
          ..._vatFields(l10n),
          const SizedBox(height: AppSpacing.md),
          ..._identifierFields(l10n),
          const SizedBox(height: AppSpacing.md),
          LegalAddressFields(street: _street, postalCode: _postalCode, city: _city),
          const SizedBox(height: AppSpacing.md),
          // The other half of the same question: who receives the file.
          ListTile(
            key: const ValueKey('legal-identity-platform'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_upload_outlined),
            title: HelpDotTitle(
              l10n.einvoiceConfigTitle,
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceOverview,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.einvoiceConfig),
          ),
          const SizedBox(height: AppSpacing.lg),
          LegalPartyFields(
            sellerKind: _sellerKind,
            customerCapacity: _customerCapacity,
            capacityName: (wire) => customerCapacityName(l10n, wire),
            onSellerKind: (kind) => setState(() => _sellerKind = kind),
            onCustomerCapacity: (wire) => setState(() => _customerCapacity = wire),
          ),
          LegalMentionFields(controllers: _mentions, sellerKind: _sellerKind),
          ..._countryFields(),
          const SizedBox(height: AppSpacing.md),
          // #869 — where the sheet is addressed. It sits with the legal
          // identity rather than the band editor because it applies
          // whether or not the workspace writes its own template.
          if (ref
              .watch(enabledFeaturesSyncProvider)
              .contains(WorkspaceFeature.invoiceAddressWindow))
            StoredAddressWindowField(
              key: const ValueKey('legal-identity-address-window-field'),
              choice: _window,
              countryCode: workspace.countryCode,
              onChanged: (window) =>
                  setState(() => _window = (window: window)),
            ),
          const SizedBox(height: AppSpacing.md),
          ListenableBuilder(
            listenable: _changes,
            builder: (context, _) => FilledButton(
              key: const ValueKey('legal-identity-save'),
              onPressed: _saving || !_dirty ? null : _save,
              child: Text(l10n.commonSave),
            ),
          ),
        ],
      ),
    ),
    );
  }
}
