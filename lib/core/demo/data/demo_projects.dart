// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the projects door (`project_work_v1`) from memory. The
// app layer installs it (lib/app/projects_door_wiring.dart), so this file
// names no projects type.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal, isoDay;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../failure/app_failure.dart';
import '../../format/decimal_input.dart';
import '../demo_clock.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/standalone/demo_standalone_domain.dart';
import 'purchases/demo_purchases_domain.dart';

/// One JSON object of the projects door.
typedef _Row = Map<String, Object?>;

/// The projects of one business, what was recorded on them, and the requests carried out, by operation and id: what each
/// one held and the draft it made.
typedef _Book = ({List<_Row> projects, List<_Row> entries, Map<String, ({String content, String? draft})> asked});

/// The answer to a request that was carried out before.
const _Row _replayed = {'replayed': true};

/// The books of a visit, by business. They belong to the visit and not to the person it is looked at through; kept beside
/// the fixture and not in it: the fixture knows no projects.
final _booksOf = Expando<Map<String, _Book>>('demo projects');

/// The Demo's projects door, in memory for the [visit], whichever person looks; without one, for this door alone. Its
/// drafts go through Money's own [sales] and [purchases], as the server's do. [vatPercent] is the business's own rate,
/// which the bill of a cost before VAT states.
Future<Map<String, Object?>> Function(String, String, Map<String, Object?>)
demoProjects(
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases, {
  double Function()? vatPercent,
  DemoFixture? visit,
}) {
  final books = visit == null ? <String, _Book>{} : _booksOf[visit] ??= {};
  return (w, op, data) async {
    final book = books.putIfAbsent(
      w,
      () => w == demoFreelancerSpaceId ? _kesslerBook() : (projects: <_Row>[], entries: <_Row>[], asked: {}),
    );
    if (op == 'list') {
      return {'projects': book.projects, 'entries': book.entries};
    }
    if (const {'create', 'add', 'convert', 'remove'}.contains(op) && data['id'] == null) {
      throw _refused('id', 'missing');
    }
    if (op == 'create' && _asked(book, op, data)) return _replayed;
    if (const {'create', 'update', 'add', 'convert'}.contains(op)) _checkDecimals(data, _decimalsOf(visit, w));
    if (op == 'create') {
      // Amounts are numbers once filed, as the server answers them.
      final budget = data['budget'] as String?;
      book.projects.add({
        ...data,
        'budget': budget == null ? null : num.parse(budget),
      });
      _keep(book, op, data);
      return {};
    }
    if (op == 'update') {
      _change(book, data);
      return {};
    }
    final documents = (sales: sales, purchases: purchases, vatPercent: vatPercent?.call() ?? 0);
    return _onProject(book, w, op, data, documents);
  };
}

/// Where the documents of a project are made, and the VAT a supplier's bill states.
typedef _Documents = ({
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases,
  double vatPercent,
});

/// The decimals of the currency of the business [w] of [visit]; two without a visit.
int _decimalsOf(DemoFixture? visit, String w) =>
    switch (visit?.workspaces.target(w)?.currencyCode) {
      final code? => Currencies.minorDigits(code),
      null => 2,
    };

/// Carries out [op] with [data] on the project it names, or on one of its entries.
Future<_Row> _onProject(_Book book, String w, String op, _Row data, _Documents documents) async {
  final project = book.projects.where((p) => p['id'] == data['project']).firstOrNull;
  if (project == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown project');
  if (op == 'add' || op == 'convert') {
    if (_asked(book, op, data)) return _replayed;
    _file(book, project, data, converting: op == 'convert');
    _keep(book, op, data);
    return {};
  }
  if (op == 'invoice') return _invoiceOnce(book, w, project, data, documents);
  final e = book.entries.where((r) => r['id'] == data['id'] && r['project'] == project['id']).firstOrNull;
  if (e == null && op == 'remove') return _replayed;
  if (e == null) throw const Refusal(code: PgCode.noDataFound, message: 'unknown entry');
  if (op == 'remove' && e['invoice'] == null && e['bill'] == null) {
    book.entries.remove(e);
    return {};
  }
  final commands = documents.sales();
  if (op == 'draft' && commands is DemoStandaloneInvoiceCommands) {
    return _draft(commands, e['invoice']! as String);
  }
  if (op != 'bill') throw _refused('op', 'invalid');
  await _bill(commands, documents.purchases(), w, project, e, documents.vatPercent);
  return {};
}

/// The invoice draft of [project] under the request of [data]: made once, and answered as it stands when asked again.
Future<_Row> _invoiceOnce(_Book book, String w, _Row project, _Row data, _Documents documents) async {
  final commands = documents.sales();
  if (commands is! DemoStandaloneInvoiceCommands) throw StateError('Unknown action');
  if (_draftAsked(book, data) case final draft?) {
    if (commands.drafts[draft] == null) throw _refused('draft', 'unknown');
    return {..._draft(commands, draft), ..._replayed};
  }
  final made = await _invoice(commands, documents.purchases(), w, book, project, documents.vatPercent);
  if (data['request_id'] case final String id) {
    book.asked['invoice:$id'] = (content: '${data['project']}', draft: made['draft_id'] as String);
  }
  return made;
}

/// The refusal of the value under [field] for [reason], as the server words it.
Refusal _refused(String field, String reason, {int? digits}) => Refusal(
  code: DkCode.dkg11,
  message: '$field $reason',
  details: jsonEncode({'field': field, 'reason': reason, 'digits': ?digits}),
);

/// Whether the request [op] with [data] was carried out before; other content under its id is refused. An event
/// converted with other values is told apart by the event itself, which is one no more.
bool _asked(_Book book, String op, _Row data) {
  final before = book.asked['$op:${data['id']}'];
  if (before?.content == jsonEncode(data)) return true;
  final held = op == 'create' ? book.projects : book.entries;
  if (op != 'convert' && (before != null || held.any((r) => r['id'] == data['id']))) {
    throw const Refusal(code: DkCode.dkg30, message: 'this id already holds another record');
  }
  return false;
}

/// Keeps the request [op] with [data] as carried out.
void _keep(_Book book, String op, _Row data) =>
    book.asked['$op:${data['id']}'] = (content: jsonEncode(data), draft: null);

/// The draft the invoice request of [data] made before, null for a new one; an id used for another project is refused.
String? _draftAsked(_Book book, _Row data) {
  final before = book.asked['invoice:${data['request_id']}'];
  if (before != null && before.content != '${data['project']}') {
    throw const Refusal(code: DkCode.dkg30, message: 'this id was used for another project');
  }
  return before?.draft;
}

/// Refuses an amount of [data] with more than [decimals] decimals.
void _checkDecimals(_Row data, int decimals) {
  for (final field in const ['sell', 'cost', 'cost_net', 'budget']) {
    if (data[field] case final amount? when ExactDecimal.parse(withoutEmptyDecimals('$amount')).scale > decimals) {
      throw _refused(field, 'precision', digits: decimals);
    }
  }
}

/// #5012 -- Kessler Conseil's project, for the freelancer's walk: the Domaine des Aires' website, two hours of design
/// recorded two days ago at 10:00, a hosting sold yesterday, and a review planned tomorrow at 09:00 (on the calendar,
/// not invoiced).
_Book _kesslerBook() {
  final today = demoDateOf(demoSeedNow);
  String day(int offset) => isoDay(DateTime(today.year, today.month, today.day + offset));
  String at(int offset, int hour) =>
      demoAt(today.year, today.month, today.day + offset, hour).toIso8601String();
  return (
    projects: <_Row>[
      {
        'id': 'kessler-project-website',
        'title': 'Vineyard website',
        'category': 'Consulting',
        'category_id': null,
        'customer': 'kessler-customer-aires',
        'starts': day(-14),
        'ends': null,
        'hours': 20,
        'budget': 2000,
      },
    ],
    entries: <_Row>[
      {'id': 'kessler-entry-review', 'project': 'kessler-project-website', 'kind': 'Event', 'label': 'Review',
        'day': day(1), 'at_time': at(1, 9), 'minutes': 60},
      {'id': 'kessler-entry-hosting', 'project': 'kessler-project-website', 'kind': 'Sale', 'label': 'Hosting',
        'day': day(-1), 'minutes': 1, 'sell': 120},
      {'id': 'kessler-entry-design', 'project': 'kessler-project-website', 'kind': 'Time', 'label': 'Design',
        'day': day(-2), 'at_time': at(-2, 10), 'minutes': 120, 'sell': 90},
    ],
    asked: {},
  );
}

/// Changes the project with the id of [data] to its values, as the server
/// does: refused when it is unknown or entries would lie outside its period,
/// with the server's detail naming how many.
void _change(_Book book, _Row data) {
  final current = book.projects.where((p) => p['id'] == data['id']).firstOrNull;
  if (current == null) throw StateError('Unknown project');
  final at = book.projects.indexOf(current);
  final starts = data['starts'] as String;
  final ends = data['ends'] as String?;
  final outside = book.entries.where((e) {
    if (e['project'] != data['id']) return false;
    final day = e['day'] as String;
    return day.compareTo(starts) < 0 || ends != null && day.compareTo(ends) > 0;
  }).length;
  if (outside > 0) {
    throw Refusal(
      code: DkCode.dkg11,
      message: 'entries lie outside the project dates',
      details: jsonEncode({
        'field': 'day',
        'reason': 'outside_project',
        'entries': outside,
      }),
    );
  }
  final budget = data['budget'] as String?;
  book.projects[at] = {
    ...book.projects[at],
    ...data,
    'budget': budget == null ? null : num.parse(budget),
  };
}

/// Adds the entry [data] inside the project's period; [converting] replaces
/// the scheduled event it was made from.
void _file(_Book book, _Row project, _Row data, {required bool converting}) {
  final day = data['day'] as String;
  if (day.compareTo(project['starts'] as String) < 0 ||
      project['ends'] != null && day.compareTo(project['ends'] as String) > 0) {
    throw _refused('day', 'outside_project');
  }
  if (converting) {
    final event = book.entries.where((r) => r['id'] == data['id'] && r['kind'] == 'Event').firstOrNull;
    if (event == null) {
      throw Refusal(
        code: DkCode.dk409,
        message: 'the event changed',
        details: jsonEncode({'reason': 'event_changed'}),
      );
    }
    book.entries.remove(event);
  }
  book.entries.insert(0, {
    ...data,
    for (final k in ['sell', 'cost', 'cost_net'])
      if (data[k] != null) k: num.parse(data[k] as String),
  });
}

/// The sales draft [id] as it stands now, in the words the invoice editor reads.
_Row _draft(DemoStandaloneInvoiceCommands commands, String id) {
  final d = commands.drafts[id]!;
  return {
    'issued': d.invoiceId,
    'draft_id': id,
    'customer': d.draft.subjectMemberId,
    'day': d.draft.serviceDay,
    'due': d.draft.dueDay,
    'order': d.draft.purchaseOrder,
    'reference': d.draft.buyerReference,
    'revision': d.revision,
    'lines': d.draft.linesWire(),
  };
}

/// One sales draft of the open time and sales of [project], as the server makes it: the time first, then the sales,
/// each in the order it was done and named after the project; a partner's time also makes its supplier bill. Nothing
/// open is refused.
Future<_Row> _invoice(
  DemoStandaloneInvoiceCommands sales,
  PurchaseRepository purchases,
  String w,
  _Book book,
  _Row project,
  double vatPercent,
) async {
  final open = [
    for (final e in book.entries)
      if (e['project'] == project['id'] && (e['kind'] == 'Time' || e['kind'] == 'Sale') &&
          e['invoice'] == null && e['bill'] == null)
        e,
  ]..sort((a, b) {
      final kind = (b['kind'] as String).compareTo(a['kind'] as String);
      return kind != 0 ? kind : (a['day'] as String).compareTo(b['day'] as String);
    });
  if (open.isEmpty) {
    throw Refusal(
      code: DkCode.dkg11,
      message: 'nothing open to invoice',
      details: jsonEncode({'field': 'entries', 'reason': 'none_open'}),
    );
  }
  final last = open.map((e) => e['day'] as String).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
  final saved = await sales.saveDraft(
    workspaceId: w,
    draft: StandaloneDraft(
      subjectMemberId: project['customer'] as String,
      serviceDate: DateTime.parse(last),
      dueOn: DateTime.parse(last),
      lines: [
        for (final e in open)
          StandaloneLine(
            description: '${project["title"]} · ${e["label"]}',
            quantity: e['kind'] == 'Time' ? _hours(e['minutes'] as int) : '1',
            unitCode: e['kind'] == 'Time' ? 'hour' : 'piece',
            unitLabel: e['kind'] == 'Time' ? 'h' : 'pc',
            unEceCode: e['kind'] == 'Time' ? 'HUR' : 'C62',
            unitPrice: '${e['sell']}',
          ),
      ],
    ),
  );
  for (final e in open) {
    e['invoice'] = saved.draftId;
    await _bill(sales, purchases, w, project, e, vatPercent);
  }
  return _draft(sales, saved.draftId);
}

/// Makes the sales draft and, with a supplier, the supplier bill of [e]: a cost before VAT makes a bill that states its
/// VAT at [vatPercent], a cost with VAT is the bill's own amount.
Future<void> _bill(
  StandaloneInvoiceCommands sales,
  PurchaseRepository purchases,
  String w,
  _Row project,
  _Row e,
  double vatPercent,
) async {
  final entryId = '${e['id']}';
  final timed = e['kind'] == 'Time';
  final minutes = timed ? e['minutes'] as int : 60;
  final quantity = minutes / 60;
  final description = '${project["title"]} · ${e["label"]}';
  final day = DateTime.parse(e['day'] as String);
  if (e['invoice'] == null && e['kind'] != 'Purchase') {
    final saved = await sales.saveDraft(
      workspaceId: w,
      draft: StandaloneDraft(
        subjectMemberId: project['customer'] as String,
        serviceDate: day,
        dueOn: day,
        lines: [
          StandaloneLine(
            description: description,
            quantity: _hours(minutes),
            unitCode: timed ? 'hour' : 'piece',
            unitLabel: timed ? 'h' : 'pc',
            unEceCode: timed ? 'HUR' : 'C62',
            unitPrice: '${e['sell']}',
          ),
        ],
      ),
    );
    e['invoice'] = saved.draftId;
  }
  if (e['supplier'] != null && e['bill'] == null) {
    final net = e['cost_net'] as num?;
    final asked = ((net ?? e['cost'] as num) * quantity * 100).round();
    final tax = net == null || vatPercent == 0 ? null : (asked * vatPercent / 100).round();
    e['bill'] = await purchases.saveDraft(
      w,
      entryId,
      PurchaseBillDraft.withLines(
        supplierId: e['supplier'] as String,
        lines: [PurchaseLineDraft(grossCents: asked + (tax ?? 0), taxCents: tax, description: description)],
      ),
    );
  }
}

/// [minutes] as hours in decimal text with six places, as the server's
/// `round(minutes / 60.0, 6)`.
String _hours(int minutes) {
  // millionths of an hour in the minutes past the hour: rem / 60 * 10^6, rounded
  final rest = (minutes % 60 * 50000 + 1) ~/ 3;
  return '${minutes ~/ 60}.${rest.toString().padLeft(6, '0')}';
}
