// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account a country's chart suggests for the owner's own money: another one for a sole trader than for a company, and
// none where the legal form is not known or no source names one. A suggestion becomes an account when a person adds it.
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/jurisdiction/installed_legal_forms.dart';
import 'package:deskilo/core/ui/form_kit.dart' show FormControllers;
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/save_book_profile.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/presentation/books/suggested_chart_task.dart';
import 'package:deskilo/features/money/presentation/widgets/tax_reference_account_value.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

/// The chart suggested to a business of [country] with the legal form [form].
List<SuggestedAccount> _chart(String country, String form) => suggestedAccounts(
  workspaceId: 'ws',
  issuerSiteId: 's1',
  countryCode: country,
  regime: VatRegime.vatRegistered,
  legalForm: form,
);

/// The accounts it names for own money: what for, the number and the type.
List<(String, String, AccountType)> _own(String country, String form) => [
  for (final a in _chart(country, form))
    if (a.role == BookRole.ownMoney) (a.qualifier ?? '', a.account.code, a.account.type),
];

/// The rows of the reference that name an account for own money.
final List<TaxReferenceRow> _rows = [
  for (final r in ActiveTaxReference.current.rows)
    if (r.value case AccountMapValue(:final role) when role.startsWith('own_money')) r,
];

void main() {
  test('a sole trader and a company are suggested another account', () {
    expect(_own('FR', 'ei'), [('', '108000', AccountType.equity)]);
    for (final form in ['eurl', 'sarl', 'sas', 'sasu', 'sa', 'snc', 'sci']) {
      expect(_own('FR', form), [('', '455000', AccountType.liability)], reason: form);
    }
    expect(_own('DE', 'ek'), [('in', '1890', AccountType.equity), ('out', '1800', AccountType.equity)]);
    expect(_own('DE', 'gmbh'), [('', '0730', AccountType.liability)]);
    expect(_own('ES', 'autonomo'), [('', '550', AccountType.equity)]);
    expect(_own('ES', 'sl'), [('', '551', AccountType.liability)]);
    expect(_own('CH', 'sole'), [('', '2850', AccountType.equity)]);
  });

  test('none is suggested for a form nobody named, for an association, or where no source names one', () {
    for (final (country, form) in [
      ('FR', ''), ('FR', 'association'), ('DE', ''), ('DE', 'ev'), ('DE', 'kg'), ('DE', 'ag'), ('ES', ''), ('CH', ''),
      ('CH', 'gmbh'), ('IT', ''), ('GB', ''), ('US', ''), ('CA', ''), ('AT', ''), ('BE', ''), ('LU', ''), ('NL', ''),
    ]) {
      expect(_own(country, form), isEmpty, reason: '$country $form');
    }
  });

  test('every form a suggestion names is one its country lists, once, and nobody confirmed the suggestion', () {
    expect(_rows, isNotEmpty);
    for (final row in _rows) {
      final value = row.value as AccountMapValue;
      final listed = {for (final f in installedLegalForms(row.country)) f.code};
      expect(value.legalForms, isNotEmpty, reason: row.key);
      expect(listed, containsAll(value.legalForms), reason: '${row.country} ${row.key}');
      expect(row.confirmed, isFalse, reason: '${row.country} ${row.key}');
      expect(TaxValue.parse(TaxDomain.accountMap, JsonReader(value.toJson(), context: 'tax_reference')).toJson(), value.toJson());
    }
    for (final (country, form) in {for (final r in _rows) for (final f in (r.value as AccountMapValue).legalForms) (r.country, f)}) {
      expect({for (final (what, _, _) in _own(country, form)) what}, hasLength(_own(country, form).length));
    }
  });

  test('a number somebody corrects is still suggested to the same legal forms, with the type of its account', () {
    final row = _rows.map((r) => r.value).cast<AccountMapValue>().firstWhere((v) => v.account == '455000');
    final fields = FormControllers({'role': row.role, 'account': '455100', 'label': row.label});
    addTearDown(fields.dispose);
    final corrected = accountMapValueOf(fields, 'coa', row);
    expect((corrected.account, corrected.legalForms, corrected.accountType), ('455100', row.legalForms, 'liability'));
    final typed = accountMapValueOf(fields, 'coa', null);
    expect((typed.legalForms, typed.accountType), (isEmpty, ''));
  });

  test('the suggested account serves nothing else in its chart', () {
    for (final (country, form) in {for (final r in _rows) for (final f in (r.value as AccountMapValue).legalForms) (r.country, f)}) {
      final chart = _chart(country, form);
      final own = {for (final a in chart) if (a.role == BookRole.ownMoney) a.account.code};
      expect([for (final a in chart) if (own.contains(a.account.code)) a.role], everyElement(BookRole.ownMoney), reason: '$country $form');
      expect(own, hasLength(_own(country, form).length), reason: '$country $form');
    }
  });

  test('a business that has its chart is offered the account alone, and own money goes there once it is added', () async {
    final books = FakeBookProfileRepository();
    final without = [for (final a in _chart('FR', 'ei')) if (a.role != BookRole.ownMoney) a];
    final from = DateTime(2026, 10);
    await BookProfiles(books).adoptSuggested(without, effectiveFrom: from, current: const []);
    PostingBook book() => PostingBook(accounts: books.accounts, mappings: books.mappings, issuerSiteId: 's1');
    final day = DateTime(2026, 11, 14);
    expect(book().code(BookRole.ownMoney, day, qualifier: 'in'), isNull, reason: 'no other account stands in');

    final missing = missingSuggested(_chart('FR', 'ei'), books.accounts, books.mappings);
    expect([for (final a in missing) a.account.code], ['108000']);
    expect(await BookProfiles(books).adoptSuggested(missing, effectiveFrom: from, current: books.mappings), BookSaveOutcome.saved);
    expect(book().code(BookRole.ownMoney, day, qualifier: 'in'), '108000');
    expect(book().code(BookRole.ownMoney, day, qualifier: 'out'), '108000');
  });
}
