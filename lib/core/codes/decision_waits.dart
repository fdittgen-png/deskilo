// SPDX-License-Identifier: AGPL-3.0-or-later
//
// For whom a decision waits, as every answer of the server about a decision says it: a bill, a claim, a request.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// For whom a decision waits: the names the server gives (at most five) and how many more people there are.
typedef DecisionWaits = ({List<String> who, int more});

/// Nobody is named.
const DecisionWaits noDecisionWaits = (who: [], more: 0);

/// The `who` and `more` of [json], as every answer about a decision carries them.
DecisionWaits decisionWaitsOf(JsonReader json) => (
  who: [
    for (final name in json.list('who'))
      if (name is String) name,
  ],
  more: json.intOrNull('more') ?? 0,
);
