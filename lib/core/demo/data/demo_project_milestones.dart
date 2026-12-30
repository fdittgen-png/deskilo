// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The milestones of a project of the Demo, by the rules of the server's `project_milestone_v1`: what may be changed when,
// the one line the price of a milestone puts among the work, and the percentage delivered.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../../format/decimal_input.dart';
import 'demo_project_invoice.dart';
import 'demo_project_overview.dart' show demoEntryInReview, demoEntryInvoiced, demoEntryNotBillable, demoEntryReady;
import 'demo_project_team.dart';

/// What a business says of its milestones: whether the function is on, the day it is there, the decimals of its currency
/// and how far an entry is.
typedef DemoMilestoneBusiness = ({
  bool on,
  String today,
  int decimals,
  String? Function(DemoProjectRow entry) stateOf,
});

/// The changes the milestones' door takes.
const _changes = {'save', 'achieve', 'accept', 'reopen', 'archive', 'restore', 'remove'};

/// The id of the line the price of the milestone [id] puts among the work.
String _lineId(Object? id) => 'milestone-line-$id';

/// Whether the entry [e] is the line of its milestone.
bool _isLine(DemoProjectRow e) => e['milestone'] != null && e['id'] == _lineId(e['milestone']);

/// Refuses to take the line [e] of a milestone out of the work by itself: the milestone is opened again instead.
void demoKeepMilestoneLine(DemoProjectRow e) {
  if (!_isLine(e)) return;
  throw demoProjectRefused('id', 'milestone_line', more: {'way': 'reopen', 'milestone': e['milestone']});
}

/// How far the milestone [m] is, by the server's word.
String _stateOf(DemoProjectRow m) => switch (m) {
  _ when m['archived_on'] != null => 'archived',
  _ when m['achieved_on'] == null => 'planned',
  _ when m['needs_acceptance'] != true => 'achieved',
  _ when m['accepted_on'] == null => 'awaiting',
  _ => 'accepted',
};

/// The milestones and the work of one business of the Demo.
class DemoProjectMilestones {
  const DemoProjectMilestones({
    required this.projects,
    required this.entries,
    required this.rows,
    required this.asked,
    required this.business,
  });

  final List<DemoProjectRow> projects, entries;

  /// Every milestone, with `was_achieved` for one that was achieved once.
  final List<DemoProjectRow> rows;
  final DemoProjectRequests asked;
  final DemoMilestoneBusiness business;

  /// Answers [op] with [data] where it is one of the milestones: of the projects' door, or of their own, whose operations
  /// stand behind [prefix]. Null for any other.
  DemoProjectRow? answer(
    String op,
    DemoProjectRow data, {
    required String prefix,
    required String marks,
  }) => switch (op) {
    'milestones' => list(data),
    'set_milestone' => put(data) ? const {'replayed': true} : const {},
    _ when op == '$prefix$marks' => this.marks(data['project']),
    _ when op.startsWith(prefix) => run(op.substring(prefix.length), data),
    _ => null,
  };

  /// Refuses everything while the function is off; the rows stay.
  void _checkOn() {
    if (business.on) return;
    throw Refusal(code: DkCode.dkn01, message: 'milestones are off', details: jsonEncode({'reason': 'feature'}));
  }

  /// The milestones of [project], the first due first and those without a day last.
  List<DemoProjectRow> _of(Object? project) {
    final own = [...rows.where((m) => m['project'] == project)], made = {for (final (i, m) in own.indexed) m['id']: i};
    String day(DemoProjectRow m) => '${m['due'] ?? '9999'}';
    int order(DemoProjectRow a, DemoProjectRow b) => switch (day(a).compareTo(day(b))) {
      0 => made[a['id']]!.compareTo(made[b['id']]!),
      final days => days,
    };
    return own..sort(order);
  }

  /// The line of the milestone [m] among the work; null while it has none.
  DemoProjectRow? _line(DemoProjectRow m) =>
      entries.where((e) => e['id'] == _lineId(m['id'])).firstOrNull;

  /// The answer to `milestones`: those of the project [data] names, each with its state and its line.
  DemoProjectRow list(DemoProjectRow data) {
    _checkOn();
    if (!projects.any((p) => p['id'] == data['project'])) throw demoProjectRefused('project', 'unknown');
    return {
      'milestones': [
        for (final m in _of(data['project']))
          {
            ...m,
            'state': _stateOf(m),
            if (_line(m) case final line?)
              'line': {
                'id': line['id'],
                'state': business.stateOf(line),
                if (line['invoice'] != null) 'draft': line['invoice'],
              },
          }..removeWhere((key, value) => value == null || key == 'was_achieved' || key == 'project'),
      ],
    };
  }

  /// What the answer to the question [op] with [data] holds beside the work: with the first part of the dated work and its
  /// whole days, the milestones [due] on them.
  DemoProjectRow beside(String op, DemoProjectRow data, String Function(DateTime at) dayOf) =>
      op == 'dated' && data['whole_days'] == true && data['after'] == null ? due(data, dayOf) : const {};

  /// The milestones due on a day the moments of [data] touch, as the calendar is told them; [dayOf] answers the day of a
  /// moment in the business. Nothing while the function is off.
  DemoProjectRow due(DemoProjectRow data, String Function(DateTime at) dayOf) {
    if (!business.on) return const {};
    final first = dayOf(DateTime.parse('${data['from']}'));
    // the last moment is not among those asked for
    final last = dayOf(DateTime.parse('${data['to']}').subtract(const Duration(microseconds: 1)));
    return {
      'milestones': [
        for (final m in rows)
          if (m['due'] case final String day when m['archived_on'] == null)
            if (day.compareTo(first) >= 0 && day.compareTo(last) <= 0) _shown(m),
      ]..sort((a, b) => '${a['due']}'.compareTo('${b['due']}')),
    };
  }

  /// The milestones of [project] its schedule marks; none while the function is off.
  DemoProjectRow marks(Object? project) => {
    if (business.on)
      'milestones': [
        for (final m in _of(project))
          if (m['archived_on'] == null) _shown(m)..remove('project'),
      ],
  };

  /// What a day is told of the milestone [m].
  static DemoProjectRow _shown(DemoProjectRow m) => {
    for (final key in const ['id', 'project', 'title', 'due'])
      if (m[key] != null) key: m[key],
    'state': _stateOf(m),
  };

  /// What the overview of [project] says of its milestones: nothing without any, and while the function is off.
  DemoProjectRow figures(Object? project) {
    if (!business.on) return const {};
    final own = _of(project);
    final counted = own.where((m) => m['archived_on'] == null || m['achieved_on'] != null);
    int weigh(Iterable<DemoProjectRow> of) => of.fold(0, (sum, m) => sum + (m['weight']! as int));
    final next = own.where((m) => _stateOf(m) == 'planned').firstOrNull;
    return {
      if (counted.isNotEmpty)
        'percent': weigh(counted.where((m) => m['achieved_on'] != null)) * 100 ~/ weigh(counted),
      if (next != null) 'next_milestone': {for (final key in const ['id', 'title', 'due']) key: next[key]},
    };
  }

  /// How many milestones of [project] have a price and wait for the customer: they keep it open.
  int awaiting(Object? project) => !business.on
      ? 0
      : rows
          .where((m) => m['project'] == project && m['amount'] != null && _stateOf(m) == 'awaiting')
          .length;

  /// The new entry [data] as it is kept: under a milestone with a price, time is not billed unless it is an extra. An event
  /// that becomes time keeps its milestone when none is named.
  DemoProjectRow marked(DemoProjectRow data) {
    final event = entries.where((e) => e['id'] == data['id']).firstOrNull;
    final named = data['milestone'] ?? (data.containsKey('milestone') ? null : event?['milestone']);
    final kept = {...data}..remove('extra');
    if (named == null) return kept..remove('milestone');
    final m = data['milestone'] == null
        ? rows.firstWhere((m) => m['id'] == named)
        : _named(data['project'], named);
    return {...kept, 'milestone': named, if (!_bills(m, data['kind'], data['extra'])) 'billable': false};
  }

  /// Whether an entry of [kind] under [m] is billed: time under a price only as an [extra].
  static bool _bills(DemoProjectRow m, Object? kind, Object? extra) =>
      kind != 'Time' || m['amount'] == null || extra == true;

  /// The milestone [id] of [project] that takes new work.
  DemoProjectRow _named(Object? project, Object? id) {
    _checkOn();
    final m = rows.where((m) => m['id'] == id && m['project'] == project).firstOrNull;
    if (m == null) throw demoProjectRefused('milestone', 'unknown');
    if (m['archived_on'] != null) throw demoProjectRefused('milestone', 'archived');
    return m;
  }

  /// Puts the entry [data] names under a milestone, or takes it out; whether it stood so already.
  bool put(DemoProjectRow data) {
    _checkOn();
    if (!data.containsKey('milestone')) throw demoProjectRefused('milestone', 'missing');
    final project = projects.where((p) => p['id'] == data['project']).firstOrNull;
    if (project == null) throw demoProjectRefused('project', 'unknown');
    final e = entries.where((e) => e['id'] == data['id'] && e['project'] == project['id']).firstOrNull;
    if (e == null) throw demoProjectRefused('id', 'unknown');
    if (project['closed_on'] != null) throw demoProjectRefused('project', 'closed');
    demoKeepMilestoneLine(e);
    final billed = (e['billable'] ?? true) as bool, extra = data['extra'], next = data['milestone'];
    final before = rows.where((m) => m['id'] == e['milestone']).firstOrNull;
    final hour = e['kind'] == 'Time';
    var bills = billed;
    // the price of the milestone it stands under afterwards
    Object? priced;
    if (e['milestone'] == next) {
      priced = before?['amount'];
      if (extra != null && before?['amount'] != null) bills = _bills(before!, e['kind'], extra);
      if (bills == billed) return true;
    } else {
      // an hour a price included is billed again when it leaves
      bills = billed || hour && before?['amount'] != null;
      final to = next == null ? null : _named(project['id'], next);
      priced = to?['amount'];
      if (hour && priced != null) bills = _bills(to!, e['kind'], extra);
    }
    if (bills && hour && e['sell'] == null) {
      // on top of a milestone's price it needs one of its own; elsewhere it stays as it is
      if (priced != null) throw demoProjectRefused('sell', 'missing');
      bills = false;
    }
    final state = business.stateOf(e);
    if (!const [demoEntryReady, demoEntryNotBillable].contains(state)) {
      throw demoProjectRefused('id', 'not_ready', more: {'state': state});
    }
    e['milestone'] = next;
    e['billable'] = bills;
    return false;
  }

  /// Carries out the change [op] with [data], as the server's door does.
  DemoProjectRow run(String op, DemoProjectRow data) {
    _checkOn();
    if (!_changes.contains(op)) throw demoProjectRefused('op', 'invalid');
    final id = data['id'], seen = data['expected_revision'] as int?;
    if (id == null) throw demoProjectRefused('id', 'missing');
    final content = jsonEncode(data);
    final request = 'milestone_$op:$id${op == 'save' && seen == null ? '' : ':$content'}';
    if (asked[request] case final before?) {
      if (before.content != content) throw _taken();
      return const {'replayed': true};
    }
    final answer = _change(op, data, seen);
    asked[request] = (content: content, draft: null, bills: const []);
    return answer;
  }

  /// The refusal of an id that holds another milestone already.
  static Refusal _taken() => const Refusal(code: DkCode.dkg30, message: 'this id already holds another milestone');

  /// What only tidies up: a closed project takes it too, and the line stays as it is.
  static bool _isAside(String op) => op == 'archive' || op == 'restore';

  /// The project the change [op] of [m], or of a new milestone, is about. Refused where there is none, or no such milestone.
  DemoProjectRow _projectFor(String op, DemoProjectRow? m, DemoProjectRow data, int? seen) {
    final project = projects.where((p) => p['id'] == (m?['project'] ?? data['project'])).firstOrNull;
    final fresh = op == 'save' && seen == null;
    if (project == null && fresh) throw demoProjectRefused('project', 'unknown');
    final elsewhere = m != null && data['project'] != null && data['project'] != m['project'];
    if (project == null || m == null && !fresh || elsewhere) throw demoProjectRefused('id', 'unknown');
    return project;
  }

  /// Refuses a change of [m] that names no revision, or another one than it is at.
  static void _checkRevision(String op, DemoProjectRow m, int? seen) {
    if (seen == null) throw op == 'save' ? _taken() : demoProjectRefused('expected_revision', 'missing');
    if (seen == m['revision']) return;
    throw Refusal(
      code: DkCode.dk409,
      message: 'the milestone changed',
      details: jsonEncode({'reason': 'milestone_changed'}),
    );
  }

  /// Takes [m] out, which nobody achieved and no work names.
  DemoProjectRow _remove(DemoProjectRow m) {
    if (m['was_achieved'] == true || entries.any((e) => e['milestone'] == m['id'])) {
      throw demoProjectRefused('id', 'in_use', more: {'way': 'archive'});
    }
    rows.remove(m);
    return const {};
  }

  /// Checks and makes the change [op] of [data], made on the revision [seen].
  DemoProjectRow _change(String op, DemoProjectRow data, int? seen) {
    final m = rows.where((m) => m['id'] == data['id']).firstOrNull;
    if (m == null && op == 'remove') return const {'replayed': true};
    final project = _projectFor(op, m, data, seen), aside = _isAside(op);
    if (project['closed_on'] != null && !aside) throw demoProjectRefused('project', 'closed');
    if (m?['archived_on'] != null && !aside && op != 'remove') throw demoProjectRefused('id', 'archived');
    if (m != null) {
      if (_stands(op, m)) return const {'replayed': true};
      _checkRevision(op, m, seen);
      if (op == 'remove') return _remove(m);
    }
    final line = m == null ? null : _line(m), state = line == null ? null : business.stateOf(line);
    final next = op == 'save' ? _saved(m, data, project, state) : _moved(op, m!, data, project, state);
    if (m != null && next.keys.every((key) => next[key] == m[key])) return const {'replayed': true};
    final revision = next['revision'] = ((m?['revision'] ?? 0) as int) + 1;
    final held = op == 'save' && m != null && m['amount'] == null && next['amount'] != null ? _hold(m) : null;
    if (m == null) {
      rows.add(next);
    } else {
      rows[rows.indexOf(m)] = next;
    }
    if (!aside) _keepLine(next, line, state);
    return {'revision': revision, 'not_billable': ?held};
  }

  /// [m] as [op] leaves it, any change but one of its values; its line is [state].
  DemoProjectRow _moved(String op, DemoProjectRow m, DemoProjectRow data, DemoProjectRow project, String? state) =>
      switch (op) {
        'achieve' => {...m, 'achieved_on': _reachedOn(op, m, data, project), 'was_achieved': true},
        'accept' => {
          ...m,
          'accepted_on': _reachedOn(op, m, data, project),
          for (final key in const ['accepted_by', 'accepted_reference']) key: _text(data, key),
        },
        'reopen' => _reopened(m, state),
        'archive' => {...m, 'archived_on': business.today},
        _ => {...m, 'archived_on': null},
      };

  /// Whether what [op] asks of [m] stands already.
  static bool _stands(String op, DemoProjectRow m) => switch (op) {
    'achieve' => m['achieved_on'] != null,
    'accept' => m['accepted_on'] != null,
    'reopen' => m['achieved_on'] == null,
    'archive' => m['archived_on'] != null,
    'restore' => m['archived_on'] == null,
    _ => false,
  };

  /// The milestone [m], or a new one, with the values of [data], when they may be so while its line is [state].
  DemoProjectRow _saved(DemoProjectRow? m, DemoProjectRow data, DemoProjectRow project, String? state) {
    final title = _text(data, 'title', required: m == null), weight = data['weight'] ?? m?['weight'];
    if (weight == null) throw demoProjectRefused('weight', 'missing');
    if (weight is! int || weight < 1) throw demoProjectRefused('weight', 'not_positive');
    if (weight > 1000) throw demoProjectRefused('weight', 'too_large');
    final next = <String, Object?>{
      if (m == null) ...{
        'id': data['id'],
        'project': project['id'],
        'needs_acceptance': false,
        'revision': 0,
      } else
        ...m,
      'title': ?title,
      'weight': weight,
      for (final key in const ['due', 'needs_acceptance'])
        if (data.containsKey(key)) key: data[key],
      if (data.containsKey('amount')) 'amount': _amount(data['amount']),
    };
    if (const [demoEntryInReview, demoEntryInvoiced].contains(state) &&
        (next['amount'] != m!['amount'] || next['needs_acceptance'] != m['needs_acceptance'])) {
      throw demoProjectRefused('amount', 'line_$state');
    }
    if (next['due'] != m?['due']) _checkWithin(project, next['due'] as String?);
    return next;
  }

  /// The price [typed] as a number, when the server would take it; null for none.
  num? _amount(Object? typed) {
    if (typed == null) return null;
    final amount = ExactDecimal.parse(withoutEmptyDecimals('$typed')), value = num.parse('$typed');
    if (value <= 0) throw demoProjectRefused('amount', 'not_positive');
    if (value > 9999999999) throw demoProjectRefused('amount', 'too_large');
    if (amount.scale > business.decimals) throw demoProjectRefused('amount', 'precision', digits: business.decimals);
    return value;
  }

  /// The text under [key] of [data], without the space around it; null for none.
  static String? _text(DemoProjectRow data, String key, {bool required = false}) {
    final text = (data[key] as String?)?.trim() ?? '';
    if (text.isEmpty && (required || key == 'title' && data.containsKey(key))) throw demoProjectRefused(key, 'missing');
    if (text.length > 180) throw demoProjectRefused(key, 'too_long');
    return text.isEmpty ? null : text;
  }

  /// Refuses a [day] outside the dates of [project].
  static void _checkWithin(DemoProjectRow project, String? day) {
    if (day == null) return;
    final ends = project['ends'] as String?;
    if (day.compareTo(project['starts']! as String) < 0 || ends != null && day.compareTo(ends) > 0) {
      throw demoProjectRefused('day', 'outside_project');
    }
  }

  /// The day [m] is achieved or, with [op] `accept`, accepted on.
  String _reachedOn(String op, DemoProjectRow m, DemoProjectRow data, DemoProjectRow project) {
    final day = data['day'] as String? ?? business.today;
    if (op == 'accept' && m['needs_acceptance'] != true) throw demoProjectRefused('id', 'no_acceptance_needed');
    if (op == 'accept' && m['achieved_on'] == null) throw demoProjectRefused('id', 'not_achieved');
    if (day.compareTo(business.today) > 0) throw demoProjectRefused('day', 'in_future');
    if (m['achieved_on'] case final String achieved when day.compareTo(achieved) < 0) {
      throw demoProjectRefused('day', 'before_achieved');
    }
    if (m['amount'] != null) _checkWithin(project, day);
    return day;
  }

  /// [m] as it was before it was achieved, unless its line is on a draft or an invoice.
  static DemoProjectRow _reopened(DemoProjectRow m, String? state) {
    if (const [demoEntryInReview, demoEntryInvoiced].contains(state)) {
      throw demoProjectRefused('id', 'not_ready', more: {'state': state});
    }
    return {
      ...m,
      for (final key in const ['achieved_on', 'accepted_on', 'accepted_by', 'accepted_reference']) key: null,
    };
  }

  /// Takes the open hours under [m] off the invoices, whose price holds them now; how many there were.
  int _hold(DemoProjectRow m) {
    final open = [
      for (final e in entries)
        if (e['milestone'] == m['id'] && e['kind'] == 'Time' && business.stateOf(e) == demoEntryReady) e,
    ];
    for (final e in open) {
      e['billable'] = false;
    }
    return open.length;
  }

  /// Makes the [line] of [m] what its price asks for: there once it is achieved, or accepted where it has to be. A line on a
  /// draft or an invoice, as its [state] says, stays as it is.
  void _keepLine(DemoProjectRow m, DemoProjectRow? line, String? state) {
    if (const [demoEntryInReview, demoEntryInvoiced].contains(state)) return;
    final reached = m['needs_acceptance'] == true ? m['accepted_on'] : m['achieved_on'];
    if (reached == null || m['amount'] == null) {
      entries.remove(line);
      return;
    }
    final facts = {'label': m['title'], 'day': reached, 'sell': m['amount']};
    if (line != null) {
      line.addAll(facts);
      return;
    }
    entries.insert(0, {
      'id': _lineId(m['id']),
      'project': m['project'],
      'kind': 'Sale',
      'minutes': 1,
      'milestone': m['id'],
      ...facts,
    });
  }
}
