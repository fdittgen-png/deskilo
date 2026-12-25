// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- the seller's legal form. A country that lists its legal forms offers them as a pick, with the share capital
// as its own amount for the forms that carry one; the mention an invoice prints is composed from both in the seller's
// language (a legal form is a national term: SARL stays SARL). "Other" keeps the free text, and so does a country with no
// list. A text typed before is never rewritten: when it reads as a form of the list the owner is offered the entry.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/jurisdiction/installed_legal_forms.dart';
import '../../../../core/jurisdiction/legal_mention.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/language_words.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import '../invoice_documents.dart' show resolveMemberReportLanguage;

/// What the owner has chosen for the legal form: the mention (composed for a picked form, typed for "Other"), the code
/// of the picked form and the share capital in whole units of the business's currency.
/// #4938 -- minor units per whole unit of a share capital in [currency]: its own grain (1 for JPY, 1 000 for BHD); a
/// capital stored before its currency was recorded (or in one the app does not know) was kept in hundredths.
int capitalGrainOf(String currency) => Currencies.isKnown(currency) ? Currencies.minorPerMajor(currency) : 100;

class LegalFormState {
  LegalFormState()
    : text = TextEditingController(),
      capital = TextEditingController(),
      _code = TextEditingController(),
      _owns = true;

  /// A state over controllers a screen already keeps (the setup step's draft): they stay the screen's to dispose.
  LegalFormState.over(this.text, this.capital, this._code) : _owns = false;

  final TextEditingController text;
  final TextEditingController capital;
  final TextEditingController _code;
  final bool _owns;

  /// The code of the picked form; '' for a free text.
  String get code => _code.text;
  set code(String value) => _code.text = value;

  void load(InvoiceLegal legal) {
    text.text = legal.legalForm;
    code = legal.legalFormCode;
    final cents = legal.shareCapitalCents;
    capital.text = cents == null ? '' : '${cents ~/ capitalGrainOf(legal.shareCapitalCurrency)}';
  }

  /// #4938 -- the share capital typed (whole units) in [currency]'s minor units, null when none is typed.
  int? capitalCentsIn(String currency) {
    final units = int.tryParse(capital.text.trim());
    return units == null ? null : units * capitalGrainOf(currency);
  }

  /// [base] with the legal form this state holds.
  InvoiceLegal applyTo(InvoiceLegal base, String currency) =>
      base.withLegalForm(legalForm: text.text, code: code, capitalCents: capitalCentsIn(currency), currency: currency);

  /// #4646 -- fires on every keystroke in the form's fields.
  Listenable get changes => Listenable.merge([text, capital, _code]);

  void dispose() {
    if (!_owns) return;
    text.dispose();
    capital.dispose();
    _code.dispose();
  }
}

const _otherValue = '#other';

class LegalFormField extends ConsumerStatefulWidget {
  const LegalFormField({
    super.key,
    required this.state,
    required this.country,
    required this.currency,
    required this.association,
    required this.textField,
    this.onChanged,
  });

  final LegalFormState state;
  final String country;
  final String currency;

  /// Whether the seller is an association: its forms are listed first.
  final bool association;

  /// The free text field the screen already draws, shown for "Other" and for a country with no list.
  final Widget textField;
  final VoidCallback? onChanged;

  @override
  ConsumerState<LegalFormField> createState() => _LegalFormFieldState();
}

class _LegalFormFieldState extends ConsumerState<LegalFormField> {
  /// "Other" was chosen: the free text shows even while it is still empty.
  bool _other = false;

  List<LegalFormEntry> get _entries {
    final all = installedLegalForms(widget.country);
    final first = widget.association;
    return [...all.where((e) => e.association == first), ...all.where((e) => e.association != first)];
  }

  LegalFormEntry? _entry(String code) => installedLegalForms(widget.country).where((e) => e.code == code).firstOrNull;

  /// The mention of [e] in the seller's language, with the capital typed.
  String _compose(LegalFormEntry e, int? capitalCents) {
    // the seller's language, for the phrase and for the amount: the mention is the seller's legal designation
    final language = resolveMemberReportLanguage(ref);
    final words = wordsInMemory(language);
    final format = AppFormat(locale: language, currencyCode: widget.currency);
    return composeLegalMention(
      e,
      capitalTemplate: words.invoiceLegalFormCapitalPhrase('{form}', '{amount}'),
      amount: capitalCents == null ? '' : format.moneyCompact(capitalCents),
    );
  }

  void _recompose() {
    final s = widget.state;
    final e = _entry(s.code);
    if (e != null) s.text.text = _compose(e, e.takesCapital ? s.capitalCentsIn(widget.currency) : null);
    widget.onChanged?.call();
    setState(() {});
  }

  void _pick(String? value) {
    final s = widget.state;
    _other = value == _otherValue;
    if (value == null || value == _otherValue) {
      s.code = '';
      s.capital.clear();
    } else {
      s.code = value;
      if (!(_entry(value)?.takesCapital ?? false)) s.capital.clear();
    }
    _recompose();
  }

  void _useSuggestion(LegacyLegalForm found) {
    final minor = found.capitalMinor;
    widget.state
      ..code = found.entry.code
      ..capital.text = minor != null && minor % 100 == 0 ? '${minor ~/ 100}' : '';
    _recompose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    if (entries.isEmpty) return widget.textField;
    // The mention is written in the seller's language, so that is here before a form can be picked.
    ref.watch(currentWorkspaceProvider);
    final standIn = readsStandIn(ref, [languageWordsProvider(resolveMemberReportLanguage(ref))]);
    if (standIn != null) return standIn;
    final l10n = context.l10n;
    final s = widget.state;
    final picked = _entry(s.code);
    final suggestion = s.code.isEmpty && s.text.text.trim().isNotEmpty
        ? classifyLegacyLegalForm(s.text.text, entries)
        : null;
    final value = picked != null ? picked.code : (_other || s.text.text.trim().isNotEmpty ? _otherValue : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: AppDropdownField<String>(
            key: const ValueKey('legal-identity-form-pick'),
            label: l10n.invoiceLegalFormPick,
            value: value,
            items: [for (final e in entries) (e.code, _label(l10n, e)), (_otherValue, l10n.invoiceLegalFormOther)],
            itemKey: (code) => code == _otherValue ? const ValueKey('legal-form-other') : ValueKey('legal-form-$code'),
            onChanged: _pick,
          ),
        ),
        if (picked != null && picked.takesCapital)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: AppTextField(
              key: const ValueKey('legal-identity-capital'),
              controller: s.capital,
              label: l10n.invoiceLegalFormCapital(widget.currency),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => _recompose(),
            ),
          ),
        if (picked != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Text(l10n.invoiceLegalFormPrinted(s.text.text), key: const ValueKey('legal-identity-form-preview')),
          )
        else if (value == _otherValue) ...[
          if (suggestion != null)
            Card(
              key: const ValueKey('legal-identity-form-suggestion'),
              child: ListTile(
                title: Text(l10n.invoiceLegalFormSuggest(suggestion.entry.abbreviation)),
                trailing: TextButton(
                  key: const ValueKey('legal-identity-form-suggest-use'),
                  onPressed: () => _useSuggestion(suggestion),
                  child: Text(l10n.invoiceLegalFormSuggestUse),
                ),
              ),
            ),
          widget.textField,
        ],
      ],
    );
  }

  String _label(AppLocalizations l10n, LegalFormEntry e) =>
      e.abbreviation == e.name ? e.abbreviation : '${e.abbreviation} — ${e.name}';
}
