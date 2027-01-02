// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/presentation/member_customer_capacity.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/jurisdiction/installed_vat_filings.dart';
import '../../application/save_legal_identity.dart' show LegalIdentityRequest;
import '../../domain/address_window.dart';
import '../../providers/money_providers.dart';
import '../books/books_link_tile.dart';
import '../invoice_actions.dart' show watchWorkspaceTaxReference, workspaceTaxReference;
import '../widgets/address_window_field.dart';
import '../widgets/canada_tax_fields.dart';
import '../widgets/design_moved_question.dart';
import '../widgets/einvoice_identity_fields.dart';
import '../widgets/legal_identity_sections.dart';
import '../widgets/legal_identity_vat_fields.dart';
import '../widgets/swiss_letting_fields.dart';
import '../widgets/uk_land_taxation_fields.dart';
import '../widgets/usual_vat_rates.dart';
import '../widgets/vat_answer_fields.dart';

/// The workspace's LEGAL IDENTITY (0069) — owner-only, and the reason the
/// e-invoice export can be valid at all.
///
/// EN 16931 has no default for any of this: BR-CO-26 wants an identifier,
/// and which one depends on the VAT regime (BR-O-02 forbids the VAT id
/// outside the scope of VAT; BR-E-02 requires it when exempt). So the
/// screen asks how the business stands towards VAT and keeps both numbers,
/// whatever the answer.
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
  String _flatRate = '';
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
        vatId: _vatId.text,
        legalId: _legalId.text,
        // who charges VAT states no reason not to
        taxExemptionReason: _regime == VatRegime.vatRegistered ? '' : _reason.text,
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
          flatRateRegime: _flatRate,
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

  /// In Canada a business that charges VAT gives this number as its QST number, among the country's own fields.
  bool _legalIdIsQst(String country) =>
      _regime == VatRegime.vatRegistered &&
      (vatFilingOf(country)?.legalIdentityFields ?? const <String>{}).contains('canadaTax');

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
    final saved = await _store((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode));
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    _stored = _signature((id: workspace.id, countryCode: workspace.countryCode, currencyCode: workspace.currencyCode));
    ref..invalidate(myWorkspacesProvider)..invalidate(invoicePdfTemplateProvider)..invalidate(vatRatesProvider);
    if (!mounted) return;
    AppSnack.success(
      context,
      l10n.legalIdentitySaved,
    );
  }

  /// Takes [window] as the place of the recipient; null follows the country.
  void _choose(AddressWindow? window) => setState(() => _window = (window: window));

  /// Saves the fields for [business]; true once they are stored. When somebody else moved the window of the envelope since
  /// the page showed it, the person is asked which one stands, and nothing is stored before that.
  Future<bool> _store(_Business business) async {
    var layout = ref.read(invoicePdfTemplateProvider).value;
    while (true) {
      var moved = const <MovedDesign>[];
      final saved = await runGuarded(
        context,
        domain: 'money',
        message: 'legal identity save failed',
        errorText: context.l10n.workspaceGenericError,
        // The ORDER is the decision and it lives in the command (#1449):
        // the template first, because a stray window is cosmetic and a
        // stray identity is an invoice that contradicts itself.
        action: () async => moved = await movedDesignsOf(() => ref.read(legalIdentityProvider).save(
              _request(business, _window == null ? layout?.addressWindow : _window!.window),
              currentTemplate: layout,
              usualRates: usualVatRatesOf(ref, business.countryCode),
            )),
      );
      if (!saved || !mounted) return false;
      final (:part, :value) = moved.firstOrNull ?? (part: null, value: null);
      if (part == null || layout == null) return true;
      final answers = await askAboutMovedDesigns(context, moved, look: (_, _) async {});
      if (answers == null || !mounted) return false;
      final seen = layout = part.put(layout, value?.now);
      if (answers[part] == DesignAnswer.theirs) _choose(seen.addressWindow);
    }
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
      _flatRate = legal.flatRateRegime;
      _mentions.load(legal);
      _einvoice.load(legal);
      _landTax.load(legal);
  }

  /// Takes over how the business stands towards VAT: its [regime], and without VAT its [flatRate] regime.
  void _answerVat(VatRegime regime, String flatRate) => setState(() {
    _regime = regime;
    _flatRate = flatRate;
  });

  /// The fields only one country's law asks for.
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
    ];
  }

  /// #4644 -- the page's sections, each name beside its card at the desk; Save in the page's action bar.
  List<PageSection> _sections(BuildContext context, String countryCode, Set<WorkspaceFeature> features) {
    final l10n = context.l10n;
    final country = _countryFields();
    return [
        PageSection(
          id: 'status',
          title: l10n.legalSectionStatus,
          padded: true,
          children: [
            VatAnswerFields(
              key: const ValueKey('legal-identity-regime-field'),
              keyPrefix: 'legal-identity',
              value: _regime,
              onChanged: (value) => _answerVat(value, _flatRate),
              flatRate: _flatRate,
              onFlatRate: (value) => _answerVat(_regime, value),
              country: countryCode,
              reference: watchWorkspaceTaxReference(ref),
              reason: _reason,
              reasonHelper: InvoiceLegal.isAssociationKind(_sellerKind) ? l10n.invoiceLegalAssociationReasonHint : null,
            ),
            // #919 -- an association that charges no VAT is out of its scope, not exempt within it: an exempt
            // e-invoice asks for a seller VAT number a non-profit does not have (BR-E-02).
            if (InvoiceLegal.isAssociationKind(_sellerKind) && _regime == VatRegime.exempt)
              InlineBanner(
                key: const ValueKey('legal-identity-association-regime'),
                icon: Icons.info_outline,
                text: l10n.legalIdentityAssociationRegime,
              ),
            const FormGap(),
            SellerNumberFields(
              keyPrefix: 'legal-identity',
              country: countryCode,
              legalId: _legalId,
              vatId: _vatId,
              showLegalId: !_legalIdIsQst(countryCode),
            ),
          ],
        ),
        if (_regime == VatRegime.vatRegistered)
          PageSection(
            id: 'vat',
            title: l10n.legalSectionVat,
            padded: true,
            children: [
              LegalIdentityVatFields(
                reverseCharge: _reverseCharge,
                onReverseCharge: (v) => setState(() => _reverseCharge = v),
                taxPoint: _taxPoint,
                onTaxPoint: (v) => setState(() {
                  _taxPointPending = false;
                  _taxPoint = v;
                }),
                declarationPeriod: _declarationPeriod,
                onDeclarationPeriod: (v) => setState(() => _declarationPeriod = v),
                vatAccount: _vatAccount,
                country: countryCode,
                declarations: features.contains(WorkspaceFeature.vatDeclarations),
                rates: features.contains(WorkspaceFeature.vatManagement),
              ),
            ],
          ),
        PageSection(
          id: 'address',
          title: l10n.legalSectionAddress,
          help: HelpDot(l10n.helpTopicLegalIdentity, anchor: HelpAnchor.legalAddress),
          padded: true,
          children: [LegalAddressFields(country: countryCode, street: _street, postalCode: _postalCode, city: _city)],
        ),
        PageSection(
          id: 'mentions',
          title: l10n.legalSectionMentions,
          padded: true,
          children: [
            LegalPartyFields(
              sellerKind: _sellerKind,
              customerCapacity: _customerCapacity,
              capacityName: (wire) => customerCapacityName(l10n, wire),
              onSellerKind: (kind) => setState(() => _sellerKind = kind),
              onCustomerCapacity: (wire) => setState(() => _customerCapacity = wire),
            ),
            LegalMentionFields(controllers: _mentions, sellerKind: _sellerKind),
          ],
        ),
        PageSection(
          id: 'einvoice',
          title: l10n.legalSectionEinvoice,
          padded: true,
          children: [
            // Who receives the file: the other half of the same question.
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
            if (features.contains(WorkspaceFeature.invoicing))
              KeyedSubtree(
                key: _einvoiceAt,
                child: EInvoiceIdentityFields(
                  key: const ValueKey('legal-identity-einvoice'),
                  form: _einvoice,
                  country: countryCode,
                ),
              ),
          ],
        ),
        // #869 -- where the sheet is addressed: it applies whether or not the space writes its own template.
        if (features.contains(WorkspaceFeature.invoiceAddressWindow))
          PageSection(
            id: 'window',
            title: l10n.legalSectionWindow,
            padded: true,
            children: [
              StoredAddressWindowField(
                key: const ValueKey('legal-identity-address-window-field'),
                choice: _window,
                countryCode: countryCode,
                onChanged: _choose,
              ),
            ],
          ),
        if (country.isNotEmpty)
          PageSection(id: 'country', title: l10n.legalSectionCountry, padded: true, children: country),
        // #1869 -- who keeps the official books, per issuer.
        if (features.contains(WorkspaceFeature.accountingBook))
          PageSection(
            id: 'accounting',
            title: l10n.purchaseBillSectionAccounting,
            padded: true,
            children: const [BooksLinkTile()],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // #4649 -- loading, a failed read with Try again, and no business are three pictures, never one spinner
    // Only what the fields are filled from has to be the open business's own:
    // once filled, an edit of its row read again must not take the form away.
    final standIn = readsStandIn(ref, [currentWorkspaceProvider], settled: !_loaded);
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
      child: Scaffold(
      appBar: pageBar(context,
        title: l10n.legalIdentityTitle,
      ),
      body: Builder(builder: (context) {
        final features = ref.watch(enabledFeaturesSyncProvider);
        return SectionedPage(
          id: 'legal-identity',
          header: [
            Text(
              l10n.legalIdentityIntro,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const FormGap.large(),
          ],
          sections: _sections(context, workspace.countryCode, features),
          actions: [
            ListenableBuilder(
              listenable: _changes,
              builder: (context, _) => FilledButton(
                key: const ValueKey('legal-identity-save'),
                onPressed: _saving || !_dirty ? null : _save,
                child: Text(l10n.commonSave),
              ),
            ),
          ],
        );
      }),
    ),
    );
  }
}
