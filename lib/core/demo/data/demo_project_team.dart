// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who does what on the Demo's projects, and when an event was done, by the rules of the server's `project_work_v1`: a
// member or a supplier and never both, time always somebody's, an event also nobody's.
import 'dart:convert';

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';

/// The operations that say who does an event and whether it is done.
const demoTeamOperations = {'assign', 'done', 'reopen'};

/// The refusal of the value under [field] for [reason], as the server words it, with what it says [more].
Refusal demoProjectRefused(String field, String reason, {int? digits, Map<String, Object?> more = const {}}) => Refusal(
  code: DkCode.dkg11,
  message: '$field $reason',
  details: jsonEncode({'field': field, 'reason': reason, 'digits': ?digits, ...more}),
);

/// The refusal of a change to an event that is not as the app knew it.
Refusal demoEventChanged() => Refusal(
  code: DkCode.dk409,
  message: 'the event changed',
  details: jsonEncode({'reason': 'event_changed'}),
);

/// The people of the business as one request to the projects door finds them.
class DemoProjectTeam {
  const DemoProjectTeam({required this.isActive, required this.me, required this.today});

  /// Whether the member of an id may be given work: active, and no tablet.
  final bool Function(String id) isActive;

  /// The member who asks; null while nobody is known, and for a tablet.
  final String? me;

  /// The day it is in the business, `yyyy-mm-dd`.
  final String today;

  /// The member who does the new entry [data], or null for nobody. [event] is the event that becomes this time.
  /// A person who does not belong on the entry, or is no longer active, is refused as the server does.
  String? workerOf(Map<String, Object?> data, {Map<String, Object?>? event}) {
    final kind = data['kind'], supplied = data['supplier'] != null, named = data['worker'] as String?;
    if (!supplied && (kind == 'Purchase' || kind == 'Partner' && named == null)) {
      throw demoProjectRefused('supplier', 'missing');
    }
    if (kind == 'Time' && !supplied && data.containsKey('worker') && named == null) {
      throw demoProjectRefused('worker', 'missing');
    }
    if (named != null) {
      if (kind == 'Sale' || kind == 'Purchase') throw demoProjectRefused('worker', 'unexpected');
      if (supplied) throw demoProjectRefused('worker', 'not_both');
      // somebody who left may stay on the time their event becomes
      if (named != event?['worker'] && !isActive(named)) throw demoProjectRefused('worker', 'unknown');
    }
    final asksNobody = supplied || data.containsKey('worker') || kind != 'Time' && kind != 'Event';
    return asksNobody ? named : event?['worker'] as String? ?? me;
  }

  /// Carries out [op], one of the [demoTeamOperations], on the [entry]: gives it to who [data] names, says that it was
  /// done today, or opens it again. Whether it stood like that before, so that nothing changed.
  bool change(String op, Map<String, Object?> entry, Map<String, Object?> data) {
    if (entry['kind'] != 'Event') throw demoProjectRefused('id', 'not_an_event');
    if (op == 'assign') return _assign(entry, data);
    final done = op == 'done';
    // the first day stays
    if ((entry['done_on'] != null) == done) return true;
    entry['done_on'] = done ? today : null;
    return false;
  }

  /// Sets what an hour of the member [entry] puts on the team is invoiced at to the amount of [data], or takes it away;
  /// whether it stood already.
  bool rate(Map<String, Object?> entry, Map<String, Object?> data) {
    if (entry['kind'] != 'Partner' || entry['worker'] == null) throw demoProjectRefused('id', 'not_a_member');
    if (!data.containsKey('sell')) throw demoProjectRefused('sell', 'missing');
    final sell = data['sell'] == null ? null : num.parse('${data['sell']}');
    if (sell != null && sell <= 0) throw demoProjectRefused('sell', 'not_positive');
    if (sell != null && sell > _largestRate) throw demoProjectRefused('sell', 'too_large');
    if (entry['sell'] == sell) return true;
    entry['sell'] = sell;
    return false;
  }

  /// The most an entry may cost, as on the server.
  static const _largestRate = 9999999999;

  /// Gives the event [entry] to the worker of [data]; whether they do it already. What stands is asked first, so that a
  /// request sent again finds its own answer also after the event was done.
  bool _assign(Map<String, Object?> entry, Map<String, Object?> data) {
    if (!data.containsKey('worker')) throw demoProjectRefused('worker', 'missing');
    final worker = data['worker'] as String?;
    if (worker == entry['worker']) return true;
    if (entry['done_on'] != null) throw demoProjectRefused('id', 'done');
    if (data.containsKey('expected_worker') && data['expected_worker'] != entry['worker']) throw demoEventChanged();
    if (worker != null && !isActive(worker)) throw demoProjectRefused('worker', 'unknown');
    entry['worker'] = worker;
    return false;
  }
}
