// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #886 — the two renderings every document prints, pinned equal to
// their SQL twins.
//
// The invoice FREEZES what `profile_full_name` and `profile_postal_block`
// return at issue time (migration 0152); the designer preview and the
// window-envelope mirror show what the Dart functions return. If the two
// ever differ, a member sees one address on screen and posts another.
// The expected strings below are the SQL functions' actual output for
// the same input, captured by the 0152 harness on 2026-09-05.
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:flutter_test/flutter_test.dart';

const _exemple = PersonalInfo(
  firstName: ' Gaspard ',
  lastName: 'martin',
  company: 'SASU Exemple',
  street: '12 rue des Exemples, Bâtiment B 1',
  postalCode: '34500',
  city: 'Béziers',
  countryCode: 'FR',
);

void main() {
  group('full name', () {
    test(
      '"Prénom NOM": family name in capitals, trimmed — as SQL renders it',
      () {
        expect(_exemple.personName, 'Gaspard MOREAU');
      },
    );

    test('either half alone; nothing when both are blank', () {
      expect(const PersonalInfo(firstName: 'Anne').fullName, 'Anne');
      expect(const PersonalInfo(lastName: 'Dupont').fullName, 'DUPONT');
      expect(PersonalInfo.empty.fullName, '');
    });

    test('#910 — a client with no personal name IS its company', () {
      const company = PersonalInfo(company: 'SASU Exemple');
      expect(company.fullName, 'SASU Exemple');
      expect(company.personName, '', reason: 'nobody is named');
    });

    test('#912 — the COMPANY is the addressee when there is one: an '
        'invoice is owed by the organisation, and the person is named '
        'on the line below it', () {
      expect(_exemple.fullName, 'SASU Exemple');
      expect(_exemple.personName, 'Gaspard MOREAU');
    });
  });

  group('the company and the block (#910)', () {
    const company = PersonalInfo(
      company: 'SASU Exemple',
      street: '12 rue des Exemples, Bâtiment B 1',
      postalCode: '34500',
      city: 'Béziers',
      countryCode: 'FR',
    );

    test('promoted to the name line, it leaves the block — an address '
        'that repeats its own addressee is not an address', () {
      expect(
        company.postalBlock(workspaceCountry: 'FR'),
        '12 rue des Exemples, Bâtiment B 1\n34500 BÉZIERS',
      );
    });

    test('#912 — the person moves INTO the block, under the company', () {
      expect(
        _exemple.postalBlock(workspaceCountry: 'FR'),
        'Gaspard MOREAU\n12 rue des Exemples, Bâtiment B 1\n'
            '34500 BÉZIERS',
      );
    });

    test('#912 — with the title they asked for, in the reader\'s word', () {
      expect(
        _exemple
            .copyWith(courtesy: Courtesy.mr)
            .postalBlock(workspaceCountry: 'FR', courtesyWord: 'Monsieur'),
        startsWith('Monsieur Gaspard MOREAU\n'),
      );
      expect(
        _exemple
            .copyWith(courtesy: Courtesy.mrs)
            .postalBlock(workspaceCountry: 'FR', courtesyWord: 'Frau'),
        startsWith('Frau Gaspard MOREAU\n'),
      );
    });

    test('#912 — Courtesy.none prints the name alone; a title is never '
        'inferred from a name', () {
      expect(_exemple.courtesy, Courtesy.none);
      expect(
        _exemple.postalBlock(workspaceCountry: 'FR'),
        startsWith('Gaspard MOREAU\n'),
      );
    });

    test('nameAbove decides what is not repeated, so a caller printing a '
        'frozen name says which one', () {
      // An older document names the PERSON above: the company then has
      // to stay in the block rather than vanish from the letter.
      expect(
        company.postalBlock(
          workspaceCountry: 'FR',
          nameAbove: 'Gaspard MOREAU',
        ),
        startsWith('SASU Exemple\n'),
      );
    });

    test('the country still closes the block when abroad', () {
      expect(company.postalBlock(workspaceCountry: 'DE'), endsWith('\nFR'));
    });
  });

  group('postal block', () {
    test('the country code closes the block only when abroad', () {
      expect(
        _exemple.postalBlock(workspaceCountry: 'DE'),
        endsWith('\n34500 BÉZIERS\nFR'),
      );
      expect(
        _exemple.postalBlock(workspaceCountry: 'fr'),
        isNot(endsWith('FR')),
        reason: 'case must not make a French address look foreign',
      );
      expect(
        _exemple.postalBlock(),
        isNot(endsWith('FR')),
        reason: 'an unknown workspace country cannot call anything abroad',
      );
    });

    test('empty elements leave no blank lines; the name is never inside', () {
      const noCompany = PersonalInfo(street: '4 rue Silène', city: 'Pézenas');
      expect(noCompany.postalBlock(), '4 rue Silène\nPÉZENAS');
      expect(const PersonalInfo(city: 'Pézenas').postalBlock(), 'PÉZENAS');
      expect(
        const PersonalInfo(firstName: 'X', lastName: 'Y').postalBlock(),
        '',
      );
    });
  });

  group('the value', () {
    test('isEmpty and isPostalComplete', () {
      expect(PersonalInfo.empty.isEmpty, isTrue);
      expect(_exemple.isEmpty, isFalse);
      expect(_exemple.isPostalComplete, isTrue);
      expect(
        const PersonalInfo(firstName: 'A', lastName: 'B').isPostalComplete,
        isFalse,
        reason: 'a name without a place cannot be posted',
      );
    });

    test('normalized trims and upper-cases the country — what is stored', () {
      final n = const PersonalInfo(
        firstName: ' a ',
        countryCode: 'fr',
        email: ' x@y.z ',
      ).normalized();
      expect((n.firstName, n.countryCode, n.email), ('a', 'FR', 'x@y.z'));
    });

    test('round-trips through the wire keys shared with profiles and '
        'managed members', () {
      final back = PersonalInfo.fromDb(_exemple.toDb());
      expect(back, _exemple);
      expect(
        _exemple.toDb().keys,
        containsAll([
          'first_name',
          'last_name',
          'company',
          'street',
          'postal_code',
          'city',
          'country_code',
          'phone',
          'email',
          'vat_id',
          'legal_id',
        ]),
      );
    });
  });
}
