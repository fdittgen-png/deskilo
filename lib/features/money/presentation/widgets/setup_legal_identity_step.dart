// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "legal identity": the details every invoice must carry,
// prefilled from the stored identity and saved through the legal identity
// screen's own command ([LegalIdentity]). What the owner does not edit here
// (the payment clauses, the e-invoicing address, the tax point...) is
// written back exactly as stored, and the full screen is one tap away.
// Beside the form, the top of the sample invoice as it prints, redrawn as
// the owner types; above it, what to ask an accountant first. What the
// owner typed and has not saved is kept as the step's draft on the server
// (#2869), through the frame the guide hands in. Every invoice keeps the
// VAT regime it is issued with, so a new regime is confirmed before it is
// saved.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/lock_confirm.dart';
import '../../../../core/ui/setup_draft_form.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/jurisdiction/installed_coverage.dart' show CoverageOperation;
import '../../domain/invoice_report.dart';
import '../../domain/report_facts.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart' show sellerKindHere, watchWorkspaceTaxReference;
import 'country_coverage_notice.dart';
import 'legal_form_field.dart';
import 'legal_identity_hints.dart';
import 'legal_identity_sections.dart';
import 'setup_sample_invoice.dart';
import 'usual_vat_rates.dart';
import 'vat_answer_fields.dart';

class SetupLegalIdentityStep extends ConsumerStatefulWidget {
  const SetupLegalIdentityStep({
    super.key,
    required this.workspaceId,
    required this.onSaved,
    required this.draft,
  });

  final String workspaceId;

  /// Reads the workspace row again: the identity lives on it.
  final VoidCallback onSaved;

  /// Keeps what the owner typed and has not saved as the step's draft.
  final SetupDraftFrameBuilder draft;

  @override
  ConsumerState<SetupLegalIdentityStep> createState() =>
      _SetupLegalIdentityStepState();
}

class _SetupLegalIdentityStepState
    extends ConsumerState<SetupLegalIdentityStep> {
  /// The identity as stored: what an invoice prints today.
  late final _stored = ref.read(currentWorkspaceProvider).value;
  late final _regime = ValueNotifier(vatRegimeFromWire(_stored?.vatRegime));

  /// The flat-rate regime of a business without VAT, where its country has more than one.
  late final _flatRate = ValueNotifier(_legal.flatRateRegime);

  /// The fields as stored, by key.
  late final _initial = {
    'vatId': _stored?.vatId ?? '',
    'legalId': _stored?.legalId ?? '',
    'legalFormOwn': _legal.legalForm,
    'legalFormCode': _legal.legalFormCode,
    'shareCapital': _legal.shareCapitalCents == null ? '' : '${_legal.shareCapitalCents! ~/ capitalGrainOf(_legal.shareCapitalCurrency)}',
    'registration': _legal.registration,
    // The structured street starts from the free-text address, as on the
    // legal identity screen, so the owner completes rather than retypes.
    'street': (_stored?.street ?? '').isNotEmpty
        ? _stored?.street ?? ''
        : _stored?.address ?? '',
    'postalCode': _stored?.postalCode ?? '',
    'city': _stored?.city ?? '',
  };
  late final _fields = FormControllers(_initial);
  late final _form = LegalFormState.over(_fields['legalFormOwn'], _fields['shareCapital'], _fields['legalFormCode']);
  late final _changes = Listenable.merge([
    _regime,
    _flatRate,
    for (final key in const ['vatId', 'legalId', 'legalFormOwn', 'legalFormCode', 'shareCapital', 'registration'])
      _fields[key],
  ]);
  final _busy = ValueNotifier<bool>(false);

  late final _kept = SetupDraftForm(
    edits: Listenable.merge([
      _regime,
      _flatRate,
      for (final key in _initial.keys) _fields[key],
    ]),
    answers: () => {
      'vat_regime': vatRegimeWire(_regime.value),
      flatRateRegimeKey: _flatRate.value,
      for (final key in _initial.keys) key: _fields[key].text,
    },
    fill: (answers) {
      _regime.value = answers == null
          ? vatRegimeFromWire(_stored?.vatRegime)
          : vatRegimeFromWire(answers['vat_regime'] as String?);
      // a draft of an earlier app has no such answer: the stored one stands
      _flatRate.value = answers?[flatRateRegimeKey] as String? ?? _legal.flatRateRegime;
      for (final MapEntry(:key, :value) in _initial.entries) {
        _fields[key].text = switch (answers?[key]) {
          final String typed => typed,
          _ => value,
        };
      }
    },
  );

  InvoiceLegal get _legal =>
      InvoiceLegal.fromJson(_stored?.invoiceLegal ?? const {});

  /// Company or association, as the legal form in the field and the kind of the business say it while nothing is stored.
  String _sellerKind({bool watch = true}) => sellerKindHere(ref, legalFormCode: _form.code, watch: watch);

  /// [build] with whether the business sells as an association, again when another legal form is picked.
  Widget _asAssociation(Widget Function({required bool association}) build) => ListenableBuilder(
    listenable: _fields['legalFormCode'],
    builder: (_, _) => build(association: InvoiceLegal.isAssociationKind(_sellerKind())),
  );

  SellerDraft get _draft => (
    vatRegime: vatRegimeWire(_regime.value),
    vatId: _fields.text('vatId'),
    legalId: _fields.text('legalId'),
    legalForm: _fields.text('legalFormOwn'),
    registration: _fields.text('registration'),
  );

  @override
  void dispose() {
    _regime.dispose();
    _flatRate.dispose();
    _fields.dispose();
    _busy.dispose();
    super.dispose();
  }

  /// A regime other than [storedRegime] first says what every invoice
  /// keeps; true when the save may go ahead.
  Future<bool> _confirmRegime(String storedRegime) async {
    final regime = _regime.value;
    if (regime == vatRegimeFromWire(storedRegime)) return true;
    final l10n = context.l10n;
    return confirmBeforeLock(
      context,
      l10n.setupLockRegimeConfirm(vatAnswerLabel(l10n, regime)),
    );
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final stored = _stored;
    final template = ref.read(invoicePdfTemplateProvider).value;
    if (stored == null || template == null) return;
    if (!await _confirmRegime(stored.vatRegime) || !mounted) return;
    _busy.value = true;
    final saves = SavedTables(ref, const ['workspaces', 'vat_rates']);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'setup legal identity failed',
      errorText: l10n.setupGrowSaveFailed,
      action: () => ref.read(legalIdentityProvider).save((
        workspaceId: widget.workspaceId,
        vatRegime: _draft.vatRegime,
        vatId: _draft.vatId,
        legalId: _draft.legalId,
        taxExemptionReason: _regime.value == VatRegime.vatRegistered ? '' : stored.taxExemptionReason,
        street: _fields.text('street'),
        city: _fields.text('city'),
        postalCode: _fields.text('postalCode'),
        vatAccount: stored.vatAccount,
        invoiceLegal: withSellerLines(
          withSellerKind(withFlatRateRegime(stored.invoiceLegal, _flatRate.value), _sellerKind(watch: false)),
          legalForm: _draft.legalForm,
          registration: _draft.registration,
          legalFormCode: _form.code,
          shareCapitalCents: _form.capitalCentsIn(stored.currencyCode), // #4938 the currency's grain
          shareCapitalCurrency: stored.currencyCode,
        ),
        addressWindow: template.addressWindow,
      ), currentTemplate: template, usualRates: usualVatRatesOf(ref, stored.countryCode)),
    );
    unawaited(saves.refresh());
    widget.onSaved();
    if (!mounted) return;
    _busy.value = false;
    if (!ok) return;
    AppSnack.success(context, l10n.legalIdentitySaved);
    await _kept.applied();
  }

  /// The header band of the sample invoice: the seller's block as it prints.
  InvoiceReport? _top(BuildContext context) {
    final report = setupSampleReport(context, ref, seller: _draft);
    if (report == null) return null;
    return InvoiceReport(
      header: report.header,
      body: const [],
      footer: const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The save writes the template first: it waits until it is read.
    final templateRead = ref.watch(invoicePdfTemplateProvider).hasValue;
    return SetupStepLayout(
      form: widget.draft(
        form: _kept,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupStepHint('legal_identity')),
            const FormGap.large(),
            const _AskYourAccountant(),
            const FormGap(),
            // The VAT return file is what this identity feeds: say what the country's filing is in this build before
            // the owner fills in the numbers it will carry.
            CountryCoverageNotices(
              country: _stored?.countryCode ?? '',
              operations: const [CoverageOperation.vatFiling],
            ),
            const FormGap.large(),
            ListenableBuilder(
              listenable: Listenable.merge([_regime, _flatRate, _fields['legalFormCode']]),
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VatAnswerFields(
                    key: const ValueKey('setup-legal-regime-field'),
                    keyPrefix: 'setup-legal',
                    value: _regime.value,
                    onChanged: (value) => _regime.value = value,
                    flatRate: _flatRate.value,
                    onFlatRate: (value) => _flatRate.value = value,
                    association: InvoiceLegal.isAssociationKind(_sellerKind()),
                    country: _stored?.countryCode ?? '',
                    reference: watchWorkspaceTaxReference(ref),
                  ),
                  const FormGap(),
                  SellerNumberFields(
                    keyPrefix: 'setup-legal',
                    country: _stored?.countryCode ?? '',
                    legalId: _fields['legalId'],
                    vatId: _fields['vatId'],
                  ),
                ],
              ),
            ),
            const FormGap(),
            _asAssociation(
              ({required association}) => LegalFormField(
                state: _form,
                country: _stored?.countryCode ?? '',
                currency: _stored?.currencyCode ?? '',
                association: association,
                textField: AppTextField(
                  key: const ValueKey('setup-legal-form-own'),
                  controller: _fields['legalFormOwn'],
                  label: l10n.invoiceLegalFormField,
                  helper: association ? l10n.invoiceLegalFormHintAssociation : l10n.invoiceLegalFormHint,
                ),
              ),
            ),
            const FormGap(),
            _asAssociation(
              ({required association}) => AppTextField(
                key: const ValueKey('setup-legal-registration'),
                controller: _fields['registration'],
                label: l10n.invoiceLegalRegistrationField,
                helper: association
                    ? l10n.invoiceLegalRegistrationHintAssociation
                    : registrationHintOf(l10n, _stored?.countryCode ?? ''),
              ),
            ),
            const FormGap(),
            LegalAddressFields(
              country: _stored?.countryCode ?? '',
              street: _fields['street'],
              postalCode: _fields['postalCode'],
              city: _fields['city'],
            ),
            const FormGap(),
            InlineBanner(
              key: const ValueKey('setup-legal-lock'),
              icon: Icons.lock_outline,
              severity: InlineBannerSeverity.info,
              text: l10n.setupGrowLegalLock,
            ),
            const FormGap(),
            ValueListenableBuilder<bool>(
              valueListenable: _busy,
              builder: (context, busy, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  key: const ValueKey('setup-legal-save'),
                  onPressed: busy || !templateRead ? null : _save,
                  child: Text(l10n.commonSave),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('setup-legal-open-full'),
                onPressed: () => context.push(Routes.legalIdentity),
                child: Text(l10n.setupGrowLegalOpenFull),
              ),
            ),
          ],
        ),
      ),
      preview: ListenableBuilder(
        listenable: _changes,
        builder: (context, _) => Column(
          key: const ValueKey('setup-legal-preview'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.setupGrowLegalPreviewNote),
            const FormGap.small(),
            if (_top(context) case final top?) SetupSampleSheet(report: top),
          ],
        ),
      ),
    );
  }
}

/// What to ask an accountant before filling the step in.
class _AskYourAccountant extends StatelessWidget {
  const _AskYourAccountant();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      key: const ValueKey('setup-legal-ask'),
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.setupGrowLegalAskTitle,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const FormGap.small(),
            Text(l10n.setupGrowLegalAskIntro),
            for (final question in [
              l10n.setupGrowLegalAskRegime,
              l10n.setupGrowLegalAskNumber,
              l10n.setupGrowLegalAskForm,
              l10n.setupGrowLegalAskRegister,
            ])
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.help_outline),
                title: Text(question),
              ),
          ],
        ),
      ),
    );
  }
}
