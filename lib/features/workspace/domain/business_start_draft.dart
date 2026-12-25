// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has said so far about a business that does not exist yet: its kind, its further kinds, its type of shop
// and the answers given by hand. From it follow the questions still to ask and every answer, given or usual. Pure Dart.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/settings/setting_defaults.g.dart';
import 'business_profile.dart';
import 'known_business_kind.dart';
import 'setup_question.dart';

/// The topics of the page "How do you work?", in the order they are asked. A topic with several questions is one list of
/// boxes; every other one is a yes or a no.
enum StartTopic {
  places({'books_places'}),
  sessions({'gives_sessions'}),
  buyers({'members_owe_money', 'issue_invoices', 'sells_at_counter'}),
  orders({'makes_quotes', 'takes_orders', 'runs_projects'}),
  stock({'keeps_stock'}),
  vat({'vat_registered'});

  const StartTopic(this.questions);

  /// The ids of its questions in the table of questions.
  final Set<String> questions;

  /// Whether it is a list of boxes.
  bool get isList => questions.length > 1;
}

/// Where the business will be, as far as it decides what is asked: its country, and whether that has VAT.
typedef StartPlace = ({String country, bool hasVat});

/// The answers about a business before it exists.
@immutable
class BusinessStartDraft {
  const BusinessStartDraft({
    this.kind,
    this.moreKinds = const {},
    this.shopType = SettingDefaults.businessShopType,
    this.given = const {},
  });

  /// The draft as it was kept. What this app does not know is left out, so the person is asked it again.
  factory BusinessStartDraft.fromJson(Object? json) {
    final r = JsonReader.orEmpty(json, context: 'business start draft');
    final kind = KnownBusinessKind.fromCode(r.textOrAbsent('kind'));
    if (kind == null) return const BusinessStartDraft();
    final more = (r.textOrAbsent('more_kinds') ?? '').split(',');
    final given = r.objectOrAbsent('given');
    return BusinessStartDraft(
      kind: kind,
      moreKinds: {
        for (final k in KnownBusinessKind.values)
          if (k != kind && more.contains(k.code)) k,
      },
      shopType: ShopType.fromWire(r.textOrAbsent('shop_type')).wire,
      given: {
        for (final topic in StartTopic.values)
          for (final id in topic.questions)
            if (given.raw(id) case final bool yes) id: yes,
      },
    );
  }

  /// The kind; null until the person has chosen one.
  final KnownBusinessKind? kind;

  /// The further kinds, never [kind] itself.
  final Set<KnownBusinessKind> moreKinds;

  /// The type of shop; it counts only where one of the kinds asks it.
  final String shopType;

  /// The answers given by hand, by the id of the question.
  final Map<String, bool> given;

  /// Every kind; empty until one is chosen.
  Set<KnownBusinessKind> get kinds => {?kind, if (kind != null) ...moreKinds};

  /// Whether one of the kinds is asked for its type of shop.
  bool get asksShopType => kinds.any((k) => k.asksShopType);

  /// The draft with [chosen] as its kind.
  BusinessStartDraft withKind(KnownBusinessKind chosen) => _asked({...moreKinds}..remove(chosen), chosen, shopType);

  /// The draft with the further kind [k] added, or taken away.
  BusinessStartDraft withMoreKind(KnownBusinessKind k) =>
      _asked(moreKinds.contains(k) ? ({...moreKinds}..remove(k)) : {...moreKinds, k}, kind, shopType);

  /// The draft with the type of shop [type].
  BusinessStartDraft withShopType(String type) => _asked(moreKinds, kind, type);

  /// The draft with [question] answered by hand.
  BusinessStartDraft withAnswer(String question, {required bool yes}) =>
      BusinessStartDraft(kind: kind, moreKinds: moreKinds, shopType: shopType, given: {...given, question: yes});

  /// A draft of these kinds. An answer given by hand stays where one of them is asked the same question; the others go
  /// back to what is usual.
  BusinessStartDraft _asked(Set<KnownBusinessKind> more, KnownBusinessKind? first, String type) {
    final next = BusinessStartDraft(kind: first, moreKinds: more, shopType: type);
    return BusinessStartDraft(
      kind: first,
      moreKinds: more,
      shopType: type,
      given: {
        for (final MapEntry(:key, :value) in given.entries)
          if (setupQuestionOf(key) case final q? when next._isAsked(q)) key: value,
      },
    );
  }

  /// Whether [q] is asked of one of the kinds and none of them decides it.
  bool _isAsked(SetupQuestion q) => q.firstAskedOf.any(kinds.contains) && !q.decidedYesFor.any(kinds.contains);

  /// The questions to ask in [place], by their topic. A list with one box left is not asked: there is nothing to choose.
  Map<StartTopic, List<SetupQuestion>> questionsIn(StartPlace place) => {
    for (final topic in StartTopic.values)
      if ([
            for (final q in setupQuestionTable)
              if (topic.questions.contains(q.id) && _isAsked(q) && _fits(q, place)) q,
          ]
          case final asked when asked.length > (topic.isList ? 1 : 0))
        topic: asked,
  };

  /// The ids asked in [place].
  Set<String> askedIn(StartPlace place) => {
    for (final asked in questionsIn(place).values)
      for (final q in asked) q.id,
  };

  /// Every answer in [place]: the one given where it is asked, else yes where a kind decides it or usually does it.
  SetupAnswers answersIn(StartPlace place) {
    final asked = askedIn(place);
    return SetupAnswers({
      for (final q in setupQuestionTable)
        if (_fits(q, place) && ((asked.contains(q.id) ? given[q.id] : null) ?? _usual(q))) q.id,
    }).settled;
  }

  /// What a business of these kinds answers to [q] when nobody says otherwise.
  bool _usual(SetupQuestion q) =>
      q.decidedYesFor.any(kinds.contains) || (q.askedOf.any(kinds.contains) && q.usualYes.any(kinds.contains));

  /// Whether a business in [place] can be asked [q].
  static bool _fits(SetupQuestion q, StartPlace place) =>
      q.fitsCountry(place.country) && (place.hasVat || !StartTopic.vat.questions.contains(q.id));

  /// The draft as it is kept on the device.
  Map<String, Object?> toJson() => {
    'kind': kind?.code,
    'more_kinds': [for (final k in moreKinds) k.code].join(','),
    'shop_type': shopType,
    'given': given,
  };

  @override
  bool operator ==(Object other) =>
      other is BusinessStartDraft &&
      other.kind == kind &&
      other.moreKinds.length == moreKinds.length &&
      other.moreKinds.containsAll(moreKinds) &&
      other.shopType == shopType &&
      other.given.length == given.length &&
      given.entries.every((e) => other.given[e.key] == e.value);

  @override
  int get hashCode => Object.hash(
    kind,
    Object.hashAllUnordered(moreKinds),
    shopType,
    Object.hashAllUnordered([for (final e in given.entries) (e.key, e.value)]),
  );
}
