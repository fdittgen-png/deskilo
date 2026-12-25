// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one order of a word where a service is in view: the activity's own, its kind's, the business's own, the kind of
// business's, the product's; each step missing in turn, in two languages.
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/activity_words_provider.dart';
import 'package:deskilo/features/money/providers/service_activity_provider.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _key = 'sessionTimetablePractitioner';

/// What a business says of its activities, with the words of the app's own kinds.
final _business = ServiceActivityBusiness(
  kinds: (_) => const [],
  kindName: (_, _) => null,
  kindWord: (l10n, kind, key) => kindWordsOf(kind)?.call(l10n, key),
  settings: const AsyncLoading<SettingsSet>(),
  readSettingsAgain: () {},
  settingName: (_, key) => key,
  settingValue: (_, _, _) => '',
  settingProblem: (_, _) => '',
);

/// The activity of a service in a category of [variant] with the words [own].
ActivityWords? _activity({String? variant, Map<String, Map<String, String>> own = const {}, bool retired = false}) =>
    ServiceActivityWords.of(
      const [ServiceItem(id: 's', workspaceId: 'w', name: 'Lesson', priceCents: 0, active: true, categoryId: 'c')],
      [
        ServiceCategory(
          id: 'c',
          code: 'c',
          label: 'C',
          sortOrder: 0,
          retired: retired,
          activity: ServiceActivity(variant: variant, words: own),
        ),
      ],
      _business,
    ).of('s');

void main() {
  tearDown(Lexicon.reset);

  for (final (language, own, business) in [('en', 'Linguist', 'Guide'), ('de', 'Sprachkraft', 'Leitung')]) {
    testWidgets('$language: each step speaks once those before it are missing', (tester) async {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      String word(ActivityWords? activity) => lexiconWord(l10n, key: _key, fallback: 'product', activity: activity);
      final owned = {language: {_key: own}};
      Lexicon.install({language: {_key: business}});
      Lexicon.installKindWords(kindWordsOf('practice'));

      expect(word(_activity(variant: 'languages', own: owned)), own);
      expect(word(_activity(variant: 'languages')), kindWordsOf('languages')!(l10n, _key));
      expect(word(_activity(own: owned)), own, reason: 'a category without a kind has its own words');
      expect(word(_activity(variant: 'bakery')), business, reason: 'an unknown kind says nothing');
      expect(word(_activity()), business);
      expect(word(null), business);
      Lexicon.install(null);
      expect(word(_activity()), kindWordsOf('practice')!(l10n, _key));
      Lexicon.installKindWords(null);
      expect(word(_activity()), 'product');
      expect(word(_activity(variant: 'bakery')), 'product');

      expect(word(_activity(variant: 'languages', own: owned, retired: true)), own);
      final other = {language == 'en' ? 'de' : 'en': {_key: 'x'}};
      expect(word(_activity(variant: 'yoga', own: other)), 'product', reason: 'a word of another language is not said');
    });
  }

  testWidgets('a page says the same as the words without a page', (tester) async {
    late String shown;
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('de'),
        delegates: AppLocalizations.localizationsDelegates,
        child: Builder(
          builder: (context) {
            shown = lexiconText(context, key: _key, fallback: 'product', activity: _activity(variant: 'languages'));
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    expect(shown, kindWordsOf('languages')!(await AppLocalizations.delegate.load(const Locale('de')), _key));
  });

  test('a category that only names a room is an activity and leaves every word to the business', () {
    const category = ServiceCategory(
      id: 'a',
      code: 'a',
      label: 'a',
      sortOrder: 0,
      retired: false,
      activity: ServiceActivity(roomIds: {'hall'}),
    );
    expect((category.isActivity, category.speaks), (true, false));
    final words = ServiceActivityWords.of(
      const [ServiceItem(id: '1', workspaceId: 'w', name: 'Flow', priceCents: 0, active: true, categoryId: 'a')],
      const [category],
      _business,
    );
    expect(words.of('1'), isNull);
  });

  test('a name in two activities, and services of two, leave the word to the business', () {
    ServiceCategory category(String id, String variant) => ServiceCategory(
      id: id,
      code: id,
      label: id,
      sortOrder: 0,
      retired: false,
      activity: ServiceActivity(variant: variant),
    );
    ServiceItem service(String id, String name, String category) =>
        ServiceItem(id: id, workspaceId: 'w', name: name, priceCents: 0, active: true, categoryId: category);
    final words = ServiceActivityWords.of(
      [service('1', 'Taster', 'a'), service('2', 'Taster', 'b'), service('3', 'Flow', 'a'), service('4', 'Hire', '')],
      [category('a', 'studio'), category('b', 'languages')],
      _business,
    );
    expect(words.named('Taster'), isNull);
    expect(words.named('Flow'), same(words.of('3')));
    expect(words.named('Unknown'), isNull);
    expect(words.ofAll(['1', '3']), same(words.of('1')));
    expect(words.ofAll(['1', '2']), isNull);
    expect(words.ofAll(['1', '4']), isNull);
    expect(words.ofAll([]), isNull);
  });
}
