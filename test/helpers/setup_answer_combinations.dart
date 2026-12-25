// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every answer an owner can give, as far as the levels can tell answers apart. The setup asks more questions than can be
// combined one by one; questions the rules read in the same way (three of them ask for an organised community) stand for
// each other, so one of each such group is combined with one of every other.
import 'package:deskilo/features/workspace/domain/setup_levels.dart';

/// One question for each different way the recommendation rules read a question.
List<String> setupQuestionsByEffect() {
  final byEffect = <String, String>{};
  for (final q in setupQuestionTable) {
    final effect = [
      for (final MapEntry(key: process, value: rules) in setupRecommendationRules.entries)
        for (final rule in rules)
          if (rule.names(q.id)) '${process.name}.${rule.level} ${rule.allOf}',
    ];
    byEffect.putIfAbsent('$effect ${q.onlyAfter}', () => q.id);
  }
  return byEffect.values.toList();
}

/// Every combination of yes and no to [setupQuestionsByEffect].
Iterable<SetupAnswers> everySetupAnswers() sync* {
  final questions = setupQuestionsByEffect();
  for (var bits = 0; bits < 1 << questions.length; bits++) {
    yield SetupAnswers({
      for (final (i, q) in questions.indexed)
        if (bits & (1 << i) != 0) q,
    });
  }
}
