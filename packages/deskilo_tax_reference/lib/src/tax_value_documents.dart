// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values of the rows that say how a country's documents are made: the
// languages they are written in (#3850), the papers they are printed on
// (#3852), and the accounts its books and accounting files are written on.
part of 'tax_value.dart';

/// #3850 -- `document_language` (key `document`, the seller's country): its official [languages]
/// (ISO 639-1), usual first; whether an invoice may be in its customer's language; and the
/// language a subdivision (ISO 3166-2 without the country) requires.
class DocumentLanguageValue extends TaxValue {
  const DocumentLanguageValue({required this.languages, required this.customerLanguage, this.requiredBySubdivision = const {}});
  DocumentLanguageValue.read(JsonReader r) : this(languages: r.strings('languages'), customerLanguage: r.boolOr('customer_language', fallback: false),
      requiredBySubdivision: {for (final e in r.objectOrEmpty('required_by_subdivision').entries) if (e.value case final String l) e.key: l});
  final List<String> languages;
  final bool customerLanguage;
  final Map<String, String> requiredBySubdivision;
  @override
  TaxDomain get domain => TaxDomain.documentLanguage;
  @override
  Map<String, Object?> toJson() => {'languages': languages, 'customer_language': customerLanguage,
        if (requiredBySubdivision.isNotEmpty) 'required_by_subdivision': requiredBySubdivision};
}

/// #3852 -- `document_paper`: the usual paper, `A4` or `Letter` (null: A4), and the papers its documents may use (null: both).
class DocumentPaperValue extends TaxValue {
  const DocumentPaperValue({this.paper, this.papers});
  DocumentPaperValue.read(JsonReader r) : this(paper: r.stringOrNull('paper'), papers: r.raw('papers') == null ? null : r.strings('papers'));
  final String? paper;
  final List<String>? papers;
  @override
  TaxDomain get domain => TaxDomain.documentPaper;
  @override
  Map<String, Object?> toJson() => {'paper': ?paper, 'papers': ?papers};
}

/// `account_map`: {format, role, account?, tax_code?, label?} -- a default an
/// accounting export or the chart-of-accounts preview proposes. [format] is
/// `coa` (the country's suggested chart: [role] is `chart` for its code and
/// name, else the account's role, the key's number orders them), `fec`,
/// `datev`, `sage` or `saf_t` (what that file asks for beyond the chart).
/// #2379 `saf_t/<role>`: [account] the standard code, [label] Norway's GroupingCategory;
/// `saf_t/tax:<output|input>:<group>`: [taxCode] the standard VAT code.
/// [legalForms] and [accountType] say which businesses an account is proposed to, and as what, where that depends on them.
/// The workspace's own chart stays its `book_profile`; the accountant's
/// correction at export time always wins over these.
class AccountMapValue extends TaxValue {
  const AccountMapValue({
    required this.format,
    required this.role,
    this.account = '',
    this.taxCode = '',
    this.label = '',
    this.legalForms = const [],
    this.accountType = '',
  });

  AccountMapValue.read(JsonReader r)
      : this(
          format: r.string('format'),
          role: r.string('role'),
          account: r.stringOr('account'),
          taxCode: r.stringOr('tax_code'),
          label: r.stringOr('label'),
          legalForms: r.raw('legal_forms') == null ? const [] : r.strings('legal_forms'),
          accountType: r.stringOr('account_type'),
        );

  final String format;
  final String role;

  /// The account number (or, for the `chart` role, the chart's code).
  final String account;

  /// The export's own tax code (`T1`).
  final String taxCode;

  /// The account's name in the chart's own language.
  final String label;

  /// The legal forms whose businesses use this account, by their code; empty
  /// where every business does.
  final List<String> legalForms;

  /// The type of the account (`equity`, `liability`) where the role takes more
  /// than one; empty where the role says it.
  final String accountType;

  @override
  TaxDomain get domain => TaxDomain.accountMap;

  @override
  Map<String, Object?> toJson() => {
        'format': format,
        'role': role,
        if (account.isNotEmpty) 'account': account,
        if (taxCode.isNotEmpty) 'tax_code': taxCode,
        if (label.isNotEmpty) 'label': label,
        if (legalForms.isNotEmpty) 'legal_forms': legalForms,
        if (accountType.isNotEmpty) 'account_type': accountType,
      };
}
