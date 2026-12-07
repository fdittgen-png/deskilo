// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payment instructions form, shared by the payment methods screen and
// the setup guide's step: one field per way to pay, every one optional, in three groups with short fields in pairs
// (#4644),
// the bank-code field labelled by the country's banking scheme (#711) and
// the QR-IBAN only for a Swiss space (#2360).
import 'package:flutter/material.dart';

import '../../../../core/country/country_catalog.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/payment_details_check.dart';
import '../../domain/payment_instructions.dart';

/// One controller per field, seeded from what is stored.
class PaymentInstructionsDraft {
  PaymentInstructionsDraft(PaymentInstructions stored)
    : iban = TextEditingController(text: stored.iban),
      accountNumber = TextEditingController(text: stored.accountNumber),
      bankCode = TextEditingController(text: stored.bankCode),
      bankName = TextEditingController(text: stored.bankName),
      bic = TextEditingController(text: stored.bic),
      qrIban = TextEditingController(text: stored.qrIban),
      paypalMe = TextEditingController(text: stored.paypalMe),
      reference = TextEditingController(text: stored.reference),
      wero = TextEditingController(text: stored.wero),
      lydia = TextEditingController(text: stored.lydia),
      wise = TextEditingController(text: stored.wise) {
    // #4647 -- a field typed in again is no longer the one that was refused
    for (final (name, controller) in [('iban', iban), ('qrIban', qrIban), ('bic', bic), ('bankCode', bankCode),
        ('paypalMe', paypalMe)]) {
      // only a change of the text: leaving the field (its selection moves) keeps the problem in view
      var typed = controller.text;
      controller.addListener(() {
        if (controller.text == typed) return;
        typed = controller.text;
        if (problems.value.containsKey(name)) problems.value = {...problems.value}..remove(name);
      });
    }
  }

  /// #4647 -- what a Save found wrong, by field; each shows under its field.
  final problems = ValueNotifier<Map<String, PaymentDetailProblem>>(const {});

  /// Checks the fields for a business banking by [scheme]: true when they may be saved, else their problems show.
  bool accepted(BankingScheme scheme) {
    problems.value = paymentDetailProblems(value, scheme);
    return problems.value.isEmpty;
  }

  /// #4647 -- runs [save]; when the server refuses a payment detail (DKP03..DKP08) its problem shows under its field
  /// and false is answered. Any other failure is thrown on, for the caller's guarded action to say.
  Future<bool> savedOrShown(Future<void> Function() save) async {
    try {
      await save();
      return true;
    } on Object catch (e, st) {
      final (:code, :details) = refusalCodeOf(e);
      final refusal = paymentDetailRefusal(code, _refusedField.firstMatch(details ?? '')?.group(1));
      TraceLogger.instance.log(TraceLevel.info, 'workspace', 'payment instructions refused: $code', stackTrace: st);
      if (refusal == null) rethrow;
      problems.value = {refusal.field: refusal.problem};
      return false;
    }
  }

  final TextEditingController iban;
  final TextEditingController accountNumber;
  final TextEditingController bankCode;
  final TextEditingController bankName;
  final TextEditingController bic;
  final TextEditingController qrIban;
  final TextEditingController paypalMe;
  final TextEditingController reference;
  final TextEditingController wero;
  final TextEditingController lydia;
  final TextEditingController wise;

  List<TextEditingController> get _all => [
    iban,
    accountNumber,
    bankCode,
    bankName,
    bic,
    qrIban,
    paypalMe,
    reference,
    wero,
    lydia,
    wise,
  ];

  /// Fires on every keystroke in any field.
  Listenable get changes => Listenable.merge(_all);

  /// What the fields hold now.
  PaymentInstructions get value => PaymentInstructions(
    iban: iban.text,
    accountNumber: accountNumber.text,
    bankCode: bankCode.text,
    bankName: bankName.text,
    bic: bic.text,
    qrIban: qrIban.text,
    paypalMe: paypalMe.text,
    reference: reference.text,
    wero: wero.text,
    lydia: lydia.text,
    wise: wise.text,
  );

  /// Puts [p] into the fields (#2869: a restored setup draft).
  void fill(PaymentInstructions p) {
    iban.text = p.iban;
    accountNumber.text = p.accountNumber;
    bankCode.text = p.bankCode;
    bankName.text = p.bankName;
    bic.text = p.bic;
    qrIban.text = p.qrIban;
    paypalMe.text = p.paypalMe;
    reference.text = p.reference;
    wero.text = p.wero;
    lydia.text = p.lydia;
    wise.text = p.wise;
  }

  void dispose() {
    problems.dispose();
    for (final c in _all) {
      c.dispose();
    }
  }
}

/// The three groups of the form (#4644): the bank transfer, the wallets and links, the payment reference. The payment
/// methods page draws each as a section of its own; the setup guide draws them one after the other
/// ([PaymentInstructionsFields]).
class PaymentInstructionsGroups {
  const PaymentInstructionsGroups({
    required this.draft,
    required this.countryCode,
    required this.enabled,
  });

  final PaymentInstructionsDraft draft;

  /// The workspace's country: it names the bank-code field.
  final String countryCode;
  final bool enabled;

  Widget _field(String key, TextEditingController controller, String label, {String? name, String? helper}) =>
      ValueListenableBuilder(
        valueListenable: draft.problems,
        builder: (context, problems, _) => AppTextField(
          key: Key(key),
          controller: controller,
          enabled: enabled,
          label: label,
          helper: helper,
          error: switch (problems[name]) {
            null => null,
            final problem => _problemText(context.l10n, problem),
          },
        ),
      );

  /// The IBAN beside its BIC, the bank's name, the account number beside the bank code (#711: labelled by the
  /// country's banking scheme), and a Swiss space's QR-IBAN (#2360).
  List<Widget> bank(BuildContext context) {
    final l10n = context.l10n;
    final scheme = CountryCatalog.byCode(countryCode).scheme;
    return [
      FieldPair(
        firstFlex: 3,
        secondFlex: 2,
        first: _field('workspaceSettingsIban', draft.iban, l10n.paymentInstructionsIbanTitle, name: 'iban'),
        second: _field('workspaceSettingsBic', draft.bic, l10n.paymentBicLabel, name: 'bic'),
      ),
      const FormGap(),
      _field('workspaceSettingsBankName', draft.bankName, l10n.paymentBankNameLabel),
      const FormGap(),
      FieldPair(
        first: _field('workspaceSettingsAccountNumber', draft.accountNumber, l10n.paymentAccountNumberLabel),
        second: _field(
          'workspaceSettingsBankCode',
          draft.bankCode,
          bankCodeLabelFor(
            scheme,
            sortCode: l10n.paymentSortCodeLabel,
            routingNumber: l10n.paymentRoutingNumberLabel,
            transitNumber: l10n.paymentTransitNumberLabel,
            bankCode: l10n.paymentBankCodeLabel,
          ),
          name: 'bankCode',
        ),
      ),
      if (scheme == BankingScheme.ch) ...[
        const FormGap(),
        _field('workspaceSettingsQrIban', draft.qrIban, l10n.paymentQrIbanLabel, name: 'qrIban'),
      ],
    ];
  }

  /// PayPal beside Wise, Wero beside Lydia.
  List<Widget> wallets(BuildContext context) {
    final l10n = context.l10n;
    return [
      FieldPair(
        first: _field('workspaceSettingsPaypalMe', draft.paypalMe, l10n.paymentInstructionsPaypalLabel, name: 'paypalMe'),
        second: _field('workspaceSettingsWise', draft.wise, l10n.paymentInstructionsWiseLabel),
      ),
      const FormGap(),
      FieldPair(
        first: _field('workspaceSettingsWero', draft.wero, l10n.paymentInstructionsWeroLabel),
        second: _field('workspaceSettingsLydia', draft.lydia, l10n.paymentInstructionsLydiaLabel),
      ),
    ];
  }

  /// The reference a payer writes on a transfer, with an example under it.
  List<Widget> reference(BuildContext context) {
    final l10n = context.l10n;
    return [
      _field(
        'workspaceSettingsReference',
        draft.reference,
        l10n.paymentInstructionsReferenceLabel,
        helper: l10n.paymentInstructionsReferenceExample,
      ),
    ];
  }
}

/// The whole form in one column, the groups one after the other: the setup guide's payment step.
/// The field a payment detail refusal names in its detail (`{"field": "iban"}`).
final _refusedField = RegExp(r'"field"\s*:\s*"([a-z_]+)"');

class PaymentInstructionsFields extends StatelessWidget {
  const PaymentInstructionsFields({
    super.key,
    required this.draft,
    required this.countryCode,
    required this.enabled,
  });

  final PaymentInstructionsDraft draft;

  /// The workspace's country: it names the bank-code field.
  final String countryCode;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final groups = PaymentInstructionsGroups(draft: draft, countryCode: countryCode, enabled: enabled);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...groups.bank(context),
        const FormGap(),
        ...groups.wallets(context),
        const FormGap(),
        ...groups.reference(context),
      ],
    );
  }
}

/// #4647 -- what a person reads under a refused field.
String _problemText(AppLocalizations l10n, PaymentDetailProblem problem) => switch (problem) {
      PaymentDetailProblem.ibanShape => l10n.paymentIbanShape,
      PaymentDetailProblem.ibanCheckDigits => l10n.paymentIbanCheckDigits,
      PaymentDetailProblem.bicShape => l10n.paymentBicShape,
      PaymentDetailProblem.qrIbanRange => l10n.paymentQrIbanRange,
      PaymentDetailProblem.bankCodeShape => l10n.paymentBankCodeShape,
      PaymentDetailProblem.paypalSpace => l10n.paymentPaypalSpace,
    };
