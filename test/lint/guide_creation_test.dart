// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guides say how a workspace is created. This holds the five of them to the app: the parts carry the titles of the
// screens, the table names what each kind of business is asked, and the page of the fees names what a business without
// places finds there. A question given to another kind, or a screen renamed, fails here until the guide follows.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:flutter_test/flutter_test.dart';

const _guides = {
  'en': 'User-Guide.md',
  'fr': 'Guide-utilisateur.md',
  'de': 'Benutzerhandbuch.md',
  'es': 'Guia-de-usuario.md',
  'it': 'Guida-utente.md',
};

/// The parts of the section and the text each one is titled with, in the order of the screens.
const _parts = {
  'name': 'onboardingStepName',
  'where': 'onboardingStepWhere',
  'kind': 'onboardingStepKind',
  'work': 'onboardingStepWork',
  'plan': 'onboardingStepPlan',
  'confirm': 'onboardingStepConfirm',
};

/// A country that has VAT and whose till the app has rules for: every question that can be asked is asked there.
const StartPlace _place = (country: 'FR', hasVat: true);

/// The key of the text for [code] ("sells_at_counter") under [prefix].
String _key(String prefix, String code) =>
    prefix + code.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join();

/// What stands in [guide] between the anchor [id] and the next one, its heading first.
String _section(String guide, String id) {
  final anchor = '<!-- anchor: $id -->';
  final from = guide.indexOf(anchor);
  expect(from, isNonNegative, reason: 'the guide lacks $id');
  return guide.substring(from + anchor.length).split('<!-- anchor: ').first.trim();
}

void main() {
  for (final MapEntry(key: language, value: name) in _guides.entries) {
    group(name, () {
      final guide = File('docs/wiki/$name').readAsStringSync();
      final texts = jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync()) as Map<String, Object?>;

      test('every screen of the creation has its part, under the title the screen has', () {
        var last = -1;
        for (final MapEntry(key: part, value: title) in _parts.entries) {
          final id = 'user.start.create.$part';
          expect(_section(guide, id), startsWith('#### ${texts[title]}\n'), reason: id);
          final at = guide.indexOf('<!-- anchor: $id -->');
          expect(at, greaterThan(last), reason: '$id stands in the order of the screens');
          last = at;
        }
        expect(_section(guide, 'user.start.create.name'), contains('**${texts['onboardingUseSuggested']}**'));
        expect(_section(guide, 'user.start.create.name'), contains('**${texts['onboardingStepKind']}**'));
        expect(_section(guide, 'user.start.create.plan'), contains('**${texts['onboardingStartEmpty']}**'));
      });

      test('the table names what each kind of business is asked', () {
        final work = _section(guide, 'user.start.create.work');
        expect(work, contains('**${texts['setupQuestionVatRegistered']}**'));
        for (final kind in KnownBusinessKind.values) {
          final label = texts[_key('businessKindName', kind.code)];
          final row = work.split('\n').where((line) => line.startsWith('| $label |')).toList();
          expect(row, hasLength(1), reason: kind.code);
          final asked = [
            for (final questions in BusinessStartDraft(kind: kind).questionsIn(_place).entries)
              if (questions.key != StartTopic.vat)
                for (final q in questions.value) texts[_key('setupQuestion', q.id)],
          ];
          if (asked.isNotEmpty) expect(row.single, '| $label | ${asked.join(' · ')} |');
        }
      });

      test('the symbol beside "Monthly fee" opens a page that says what stands there without places', () {
        final fees = _section(guide, HelpAnchor.billingFeeBands);
        expect(fees, contains('**${texts['billingBandFee']}**'));
        expect(fees, contains('**${texts['billingPackages']}**'));
      });
    });
  }
}
