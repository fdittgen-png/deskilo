// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1869 B — one issuer's chart of accounts and the account each posting
// role books to. Small on purpose: the accounts a coworking issuer
// touches, reviewed by someone who manages billing, never a national
// chart library and never a guess written into the book.
//
// An account code is a STRING (leading zeroes are meaningful in more
// than one national chart). Its type and whether it takes postings are
// two facts. A role maps only to a posting account of a type that fits
// it, of the same issuer. Mappings are versioned from a date: a new
// version governs what is booked from then on and rewrites nothing
// booked before. A local book cannot start until customers, revenue and
// bank are mapped for its first day. The server enforces the same rules
// (0338).

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show AccountMapValue;

import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../../../core/vat/tax_reference_active.dart';

// The vocabulary moved into the kernel (#3376); importers of this file keep
// reading it here until the sweep rewrites them.
export 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show AccountType, BookRole;

/// Where an account came from: typed in, or taken from the suggested
/// national chart and then reviewed.
enum AccountOrigin { manual, suggested }

/// The roles a local book cannot start without.
const List<BookRole> _requiredForLocalBook = [
  BookRole.customers,
  BookRole.revenue,
  BookRole.bank,
];

/// #4645 -- whether a local book cannot start without [role] mapped.
bool bookRoleRequired(BookRole role) => _requiredForLocalBook.contains(role);

/// The longest name an account takes (0338).
const int bookAccountNameMax = 120;

/// #4645 -- why the server refused an account the person can act on: its code
/// is another account's of the issuer, or an entry kind uses it (its code,
/// type and posting flag are then kept, and it cannot be removed), or the
/// account of a cash reason would reach into a closed period.
enum BookChartRefusal { codeTaken, inUse, periodClosed }

/// #4645 -- a save or a removal the server refused for a [reason] the page words.
class BookChartRefused implements TypedRefusal {
  const BookChartRefused(this.reason);

  final BookChartRefusal reason;

  @override
  String toString() => 'BookChartRefused(${reason.name})';
}

class BookAccount {
  const BookAccount({
    required this.id,
    required this.workspaceId,
    required this.issuerSiteId,
    required this.code,
    required this.name,
    required this.type,
    required this.isPosting,
    required this.origin,
    required this.revision,
  });

  /// #2387 — read through [JsonReader].
  factory BookAccount.fromJson(Map<String, Object?> json) =>
      tryFromJson(json) ??
      (throw const FormatException('unknown account type or origin'));

  /// The account, or null when its type or origin is one this build does
  /// not know (#3884): never read as another type.
  static BookAccount? tryFromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'book_accounts');
    final type = AccountType.values.asNameMap()[r.string('account_type')];
    final origin = AccountOrigin.values.asNameMap()[r.string('origin')];
    if (type == null || origin == null) return null;
    return BookAccount(
      id: r.stringOr('id'),
      workspaceId: r.string('workspace_id'),
      issuerSiteId: r.string('issuer_site_id'),
      code: r.string('code'),
      name: r.string('name'),
      type: type,
      isPosting: r.boolOr('is_posting', fallback: false),
      origin: origin,
      revision: r.integer('revision'),
    );
  }

  /// Empty for an account not saved yet.
  final String id;
  final String workspaceId;
  final String issuerSiteId;
  final String code;
  final String name;
  final AccountType type;

  /// False for a grouping account that only sums its children.
  final bool isPosting;
  final AccountOrigin origin;

  /// What the saver expects to replace; 0 for a new account.
  final int revision;

  Map<String, Object?> toJson() => {
    'id': id,
    'workspace_id': workspaceId,
    'issuer_site_id': issuerSiteId,
    'code': code,
    'name': name,
    'account_type': type.name,
    'is_posting': isPosting,
    'origin': origin.name,
    'revision': revision,
  };
}

class BookMapping {
  const BookMapping({
    required this.id,
    required this.workspaceId,
    required this.issuerSiteId,
    required this.role,
    required this.accountId,
    required this.effectiveFrom,
    required this.revision,
    this.qualifier,
  });

  /// #2387 — read through [JsonReader].
  factory BookMapping.fromJson(Map<String, Object?> json) =>
      tryFromJson(json) ??
      (throw const FormatException('unknown role'));

  /// The mapping, or null when its role is one this build does not know
  /// (#3884): never read as another role, with or without a qualifier.
  static BookMapping? tryFromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'book_mappings');
    // #2365 (0517) — `revenue:standard` is the base and its qualifier.
    final wire = r.stringOrNull('role');
    final colon = wire?.indexOf(':') ?? -1;
    final role = BookRole.tryFromWire(
      colon < 0 ? wire : wire!.substring(0, colon),
    );
    if (role == null) return null;
    return BookMapping(
      id: r.stringOr('id'),
      workspaceId: r.string('workspace_id'),
      issuerSiteId: r.string('issuer_site_id'),
      role: role,
      qualifier: colon < 0 ? null : wire!.substring(colon + 1),
      accountId: r.string('account_id'),
      effectiveFrom: r.dateTime('effective_from'),
      revision: r.integer('revision'),
    );
  }

  final String id;
  final String workspaceId;
  final String issuerSiteId;
  final BookRole role;

  /// The rate group or provider a qualified mapping is for (`revenue:<group>`,
  /// `clearing:<provider>`), or null for the base itself.
  final String? qualifier;
  final String accountId;
  final DateTime effectiveFrom;
  final int revision;
}

enum BookAccountProblem { invalidCode, nameMissing, nameTooLong }

final _code = RegExp(r'^[0-9A-Za-z][0-9A-Za-z._-]{0,19}$');

List<BookAccountProblem> validateBookAccount(BookAccount a) => [
  if (!_code.hasMatch(a.code)) BookAccountProblem.invalidCode,
  if (a.name.trim().isEmpty) BookAccountProblem.nameMissing,
  if (a.name.trim().length > bookAccountNameMax) BookAccountProblem.nameTooLong,
];

/// #4645 -- whether an entry kind was ever mapped to [account]: the server then keeps its code, type and posting
/// flag, and refuses to remove it (0338).
bool bookAccountInUse(BookAccount account, List<BookMapping> mappings) =>
    mappings.any((m) => m.accountId == account.id);

/// #4645 -- the entry kinds booking to [account] on [day]: the version in force of each, rate groups included.
List<BookMapping> bookMappingsUsing(BookAccount account, List<BookMapping> mappings, DateTime day) {
  final latest = <String, BookMapping>{};
  for (final m in mappings) {
    if (m.issuerSiteId != account.issuerSiteId || _day(m.effectiveFrom).isAfter(_day(day))) continue;
    final key = '${m.role.wire}:${m.qualifier}';
    if (latest[key] case final held? when !_day(m.effectiveFrom).isAfter(_day(held.effectiveFrom))) continue;
    latest[key] = m;
  }
  return [
    for (final m in latest.values)
      if (m.accountId == account.id) m,
  ];
}

/// #4645 -- the versions of [role] (for the rate group [qualifier]) of [issuerSiteId], the newest first.
List<BookMapping> bookMappingHistory(
  List<BookMapping> mappings,
  String issuerSiteId,
  BookRole role, {
  String? qualifier,
}) => [
  for (final m in mappings)
    if (m.issuerSiteId == issuerSiteId && m.role == role && m.qualifier == qualifier) m,
]..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));

enum BookMappingProblem { otherIssuer, notPosting, typeMismatch }

/// Why [account] cannot take [role] for [issuerSiteId]; null if it can.
BookMappingProblem? mappingProblem(
  BookRole role,
  BookAccount account,
  String issuerSiteId,
) {
  if (account.issuerSiteId != issuerSiteId) {
    return BookMappingProblem.otherIssuer;
  }
  if (!account.isPosting) return BookMappingProblem.notPosting;
  if (!role.takes(account.type)) return BookMappingProblem.typeMismatch;
  return null;
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// The mapping of [role] for [issuerSiteId] in force on [day].
BookMapping? mappingOn(
  List<BookMapping> versions,
  String issuerSiteId,
  BookRole role,
  DateTime day,
) {
  BookMapping? best;
  for (final m in versions) {
    if (m.issuerSiteId != issuerSiteId || m.role != role) continue;
    // A qualified mapping answers for its qualifier only (#2365).
    if (m.qualifier != null) continue;
    if (_day(m.effectiveFrom).isAfter(_day(day))) continue;
    if (best == null ||
        _day(m.effectiveFrom).isAfter(_day(best.effectiveFrom))) {
      best = m;
    }
  }
  return best;
}

/// The required roles [issuerSiteId] has no mapping for on [day].
List<BookRole> missingForLocalBook(
  List<BookMapping> mappings,
  String issuerSiteId,
  DateTime day,
) => [
  for (final role in _requiredForLocalBook)
    if (mappingOn(mappings, issuerSiteId, role, day) == null) role,
];

/// #2365 — one account of the country's suggested chart, with the role
/// (and rate group) it is proposed for.
typedef SuggestedAccount = ({
  BookAccount account,
  BookRole role,
  String? qualifier,
});

const _taxRoles = {BookRole.vatOutput, BookRole.vatInput, BookRole.vatPending};

/// The country's suggested chart (the tax reference's `coa` rows, #671) as
/// unsaved drafts for one issuer, each with the role it is proposed for:
/// saved only when someone asks for it, then reviewed and re-pointed like
/// any other. No tax account where no VAT is charged, and no account of
/// another legal form than [legalForm]: while that is not known, an account
/// that depends on it is not suggested.
List<SuggestedAccount> suggestedAccounts({
  required String workspaceId,
  required String issuerSiteId,
  required String countryCode,
  required VatRegime regime,
  String legalForm = '',
}) {
  final charging = regime == VatRegime.vatRegistered;
  return [
    for (final r in ActiveTaxReference.current.chartOf(countryCode))
      if (_suggestedRole(r.role) case (final role, final qualifier)
          when (charging || !_taxRoles.contains(role)) && (r.legalForms.isEmpty || r.legalForms.contains(legalForm)))
        if (_suggestedType(r, role) case final type?)
          (
            account: BookAccount(
              id: '',
              workspaceId: workspaceId,
              issuerSiteId: issuerSiteId,
              code: r.account,
              name: r.label,
              type: type,
              isPosting: true,
              origin: AccountOrigin.suggested,
              revision: 0,
            ),
            role: role,
            qualifier: qualifier,
          ),
  ];
}

/// The type of the account [row] proposes for [role]: its own, or the role's where it names none. Null for a type this
/// build does not know: that account is not suggested.
AccountType? _suggestedType(AccountMapValue row, BookRole role) =>
    row.accountType.isEmpty ? role.type : AccountType.values.asNameMap()[row.accountType];

/// The role a chart row is proposed for: a base with an optional rate
/// group (`vat_output:reduced`); the rows name output tax `vat` (#671).
/// Null for the chart's own row.
(BookRole, String?)? _suggestedRole(String wire) {
  final colon = wire.indexOf(':');
  final base = colon < 0 ? wire : wire.substring(0, colon);
  final role = BookRole.values
      .where((v) => v.wire == (base == 'vat' ? 'vat_output' : base))
      .firstOrNull;
  return role == null ? null : (role, colon < 0 ? null : wire.substring(colon + 1));
}

/// #3884 -- the chart `book_chart` answers, with the accounts and the
/// mappings this build could not read (a type, origin or role a newer server
/// sends) left out of the lists instead of failing them: `id` -> the unknown
/// value, per kind of row, so the caller can say how many and why.
({
  List<BookAccount> accounts,
  List<BookMapping> mappings,
  Map<String, String> unreadableAccounts,
  Map<String, String> unreadableMappings,
})
bookChartFromJson(Map<String, Object?> map) {
  final badAccounts = <String, String>{};
  final badMappings = <String, String>{};
  final accounts = <BookAccount>[];
  for (final a in (map['accounts'] as List? ?? const [])) {
    final row = Map<String, Object?>.from(a as Map);
    final read = BookAccount.tryFromJson(row);
    if (read == null) {
      badAccounts['${row['id']}'] =
          'account type ${row['account_type']} / origin ${row['origin']}';
    } else {
      accounts.add(read);
    }
  }
  final mappings = <BookMapping>[];
  for (final m in (map['mappings'] as List? ?? const [])) {
    final row = Map<String, Object?>.from(m as Map);
    final read = BookMapping.tryFromJson(row);
    if (read == null) {
      badMappings['${row['id']}'] = 'book role ${row['role']}';
    } else {
      mappings.add(read);
    }
  }
  return (
    accounts: accounts,
    mappings: mappings,
    unreadableAccounts: badAccounts,
    unreadableMappings: badMappings,
  );
}

/// #3884 -- the areas under which a workspace's books count what this build
/// could not read: accounts and role mappings of the chart, and the posted
/// entries of a period. Separate, so one list never says another's count.
String booksAccountsArea(String workspaceId) => 'books:$workspaceId:accounts';
String booksMappingsArea(String workspaceId) => 'books:$workspaceId:mappings';
String booksPostingsArea(String workspaceId) => 'books:$workspaceId:postings';

/// #3913 — the book profiles a read left out.
String booksProfilesArea(String workspaceId) => 'books:$workspaceId:profiles';
