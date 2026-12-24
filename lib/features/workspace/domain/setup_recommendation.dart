// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) — the rules that turn the owner's answers into a level
// per process, each with its reason, and the additions the answers ask for or
// suggest beside them. Data rather than code: one table the levels screen
// reads. The questions themselves stand in `setup_question.dart`.
import 'package:meta/meta.dart';
import 'setup_levels.dart';

/// One rule of the recommendation: [level] for [reason] when the owner
/// answers yes to any of [anyOf] and to all of [allOf]; a rule without
/// questions always holds.
class SetupRule {
  const SetupRule(
    this.level,
    this.reason, {
    this.anyOf = const {},
    this.allOf = const {},
  });

  final String level;

  /// The reason's key, read under `setupReason`.
  final String reason;
  final Set<String> anyOf;

  /// What must be a yes as well: meeting rooms only for a business that books places.
  final Set<String> allOf;

  /// Whether [answers] call for this rule's level.
  bool holdsFor(SetupAnswers answers) =>
      (anyOf.isEmpty || anyOf.any((q) => answers[q])) && allOf.every((q) => answers[q]);

  /// Whether the rule reads the answer to [question].
  bool names(String question) => anyOf.contains(question) || allOf.contains(question);
}

/// Each process's rules, the first that holds wins; the last one of each
/// process holds always. Data rather than code: a rule is a row.
@visibleForTesting
const Map<SetupProcess, List<SetupRule>> setupRecommendationRules = {
  // The tablet at the door has no rule: it is an addition, for places or for classes, and says what it needs first.
  SetupProcess.bookings: [
    SetupRule('resources', 'several_rooms', anyOf: {'several_rooms_or_sites'}, allOf: {'books_places'}),
    SetupRule('simple', 'shared_places', anyOf: {'books_places'}),
    SetupRule('none', 'books_no_places'),
  ],
  SetupProcess.community: [
    SetupRule('organised', 'organised', anyOf: {'organised'}),
    // An association has its board (a treasurer, a secretary) and decides
    // together; a booking that waits for approval needs who approves.
    SetupRule('organised', 'association', anyOf: {'association'}),
    SetupRule('organised', 'approve_bookings', anyOf: {'approve_bookings'}),
    SetupRule('basic', 'small_community'),
  ],
  SetupProcess.money: [
    SetupRule(
      'invoices',
      'issues_invoices',
      anyOf: {'issue_invoices', 'vat_registered', 'keep_books'},
    ),
    SetupRule(
      'invoices',
      'sells_to_customers',
      anyOf: {'sells_at_counter', 'makes_quotes', 'takes_orders', 'runs_projects'},
    ),
    // More than the purchases levels need: a business that tracks what it buys is taken to sell by invoice.
    SetupRule('invoices', 'tracks_purchases', anyOf: {'tracks_purchases'}),
    SetupRule('invoices', 'keeps_stock', anyOf: {'keeps_stock'}),
    SetupRule('statements', 'members_owe', anyOf: {'members_owe_money'}),
    SetupRule('statements', 'pay_online', anyOf: {'pay_online'}),
    SetupRule('statements', 'gives_sessions', anyOf: {'gives_sessions'}),
    SetupRule('none', 'no_money'),
  ],
  SetupProcess.payments: [
    SetupRule('online', 'pay_online', anyOf: {'pay_online'}),
    SetupRule('off', 'pay_by_transfer'),
  ],
  SetupProcess.tax: [
    SetupRule('books', 'keeps_books', anyOf: {'keep_books'}),
    SetupRule('vat', 'vat_registered', anyOf: {'vat_registered'}),
    SetupRule('none', 'no_vat'),
  ],
  SetupProcess.purchases: [
    SetupRule('full', 'tracks_purchases', anyOf: {'tracks_purchases'}),
    SetupRule('expenses', 'keeps_stock', anyOf: {'keeps_stock'}),
    SetupRule('none', 'no_purchases'),
  ],
  SetupProcess.presentation: [
    SetupRule('public', 'public_page', anyOf: {'public_page'}),
    SetupRule('basic', 'members_only'),
  ],
  SetupProcess.operations: [SetupRule('basic', 'start_simple')],
  SetupProcess.assistant: [SetupRule('off', 'later')],
};

/// One recommended level and the reason it is recommended, by key.
typedef SetupRecommendation = ({String level, String reason});

/// The levels [answers] call for, each with its reason; every process is
/// named, and the result never has a gap ([setupVectorGaps] is empty). An
/// answer that makes no sense without another one counts as no.
Map<SetupProcess, SetupRecommendation> recommendSetupLevels(SetupAnswers answers) {
  final settled = answers.settled;
  return {
    for (final MapEntry(key: process, value: rules) in setupRecommendationRules.entries)
      process: () {
        final rule = rules.firstWhere((r) => r.holdsFor(settled));
        return (level: rule.level, reason: rule.reason);
      }(),
  };
}

/// Where [level] stands among the levels of [process], the lowest at 0.
int setupLevelRank(SetupProcess process, String? level) => setupLevels[process]!.indexWhere((l) => l.id == level);

/// The level a yes to [question] calls for in each process whose rules name it. Answering a question works out only
/// these processes again.
Map<SetupProcess, String> setupLevelsNaming(String question) => {
  for (final MapEntry(key: process, value: rules) in setupRecommendationRules.entries)
    if (rules.where((r) => r.names(question)).firstOrNull case final rule?) process: rule.level,
};

/// The additions a yes in [answers] asks for beside [levels] and those the answers only suggest (shown with their own
/// switch, left off until the owner switches them). An addition is asked for once its process reaches the level it
/// needs: members who owe money get invoices only where invoices are issued. One whose question calls for no level of
/// that process is asked for all the same, so the page can say what it needs first (the tablet at the door).
({Set<String> asked, Set<String> suggested}) recommendSetupAdditions(SetupAnswers answers, SetupLevelVector levels) {
  bool reached(SetupProcess p, String level) => setupLevelRank(p, levels[p]) >= setupLevelRank(p, level);
  final yes = answers.settled.yes;
  final invoices = reached(SetupProcess.money, 'invoices');
  return (
    asked: {
      for (final q in setupQuestionTable)
        if (yes.contains(q.id))
          for (final id in q.brings)
            if (setupAdditionOf(id) case final a?
                when reached(a.process, a.needs) || !setupLevelsNaming(q.id).containsKey(a.process))
              id,
    },
    suggested: {
      if (invoices) ...{'payment_reminders', 'report_design'},
      if (invoices && yes.contains('books_places')) ...{'carnets', 'guest_passes'},
      if (yes.contains('gives_sessions')) 'teachers',
      if (reached(SetupProcess.purchases, 'full')) 'premises',
    },
  );
}
