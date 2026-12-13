// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../../features/money/providers/purchase_providers.dart';
import '../../../features/money/providers/standalone_invoice_providers.dart';
import 'money/demo_standalone_invoice_commands.dart';

/// One JSON object of the projects door (`project_work_v1`).
typedef _Row = Map<String, dynamic>;

typedef _Book = ({List<_Row> projects, List<_Row> entries});

/// Lives only for this demo scope. Both documents use the same repositories as Money.
Future<Map<String, dynamic>> Function(String, String, Map<String, dynamic>) demoProjects(Ref ref) {
  final books = <String, _Book>{};
  return (w, op, data) async {
    final book = books.putIfAbsent(
      w,
      () => (projects: <_Row>[], entries: <_Row>[]),
    );
    if (op == 'list') {
      return {'projects': book.projects, 'entries': book.entries};
    }
    if (op == 'create') {
      // Amounts are numbers once filed, as the server answers them.
      final budget = data['budget'] as String?;
      book.projects.add({
        ...data,
        'budget': budget == null ? null : num.parse(budget),
      });
      return {};
    }
    final project = book.projects.singleWhere(
      (p) => p['id'] == data['project'],
    );
    if (op == 'add' || op == 'convert') {
      _file(book, project, data, converting: op == 'convert');
      return {};
    }
    final e = book.entries.singleWhere((r) => r['id'] == data['id']);
    if (op == 'remove' && e['invoice'] == null && e['bill'] == null) {
      book.entries.remove(e);
      return {};
    }
    final commands = ref.read(standaloneInvoiceCommandsProvider);
    if (op == 'draft' && commands is DemoStandaloneInvoiceCommands) {
      return _draft(commands, e);
    }
    if (op != 'bill') throw StateError('Unknown action');
    await _bill(ref, w, project, e);
    return {};
  };
}

/// Adds the entry [data] inside the project's period; [converting] replaces
/// the scheduled event it was made from.
void _file(
  _Book book,
  _Row project,
  _Row data, {
  required bool converting,
}) {
  final day = data['day'] as String;
  if (day.compareTo(project['starts'] as String) < 0 ||
      project['ends'] != null &&
          day.compareTo(project['ends'] as String) > 0) {
    throw StateError('Outside project dates');
  }
  if (converting) {
    final event = book.entries.singleWhere(
      (r) => r['id'] == data['id'] && r['kind'] == 'Event',
    );
    book.entries.remove(event);
  }
  book.entries.insert(0, {
    ...data,
    for (final k in ['sell', 'cost'])
      if (data[k] != null) k: num.parse(data[k] as String),
  });
}

_Row _draft(DemoStandaloneInvoiceCommands commands, _Row e) {
  final d = commands.drafts[e['invoice']]!;
  return {
    'issued': d.invoiceId,
    'draft_id': e['invoice'],
    'customer': d.draft.subjectMemberId,
    'day': d.draft.serviceDay,
    'due': d.draft.dueDay,
    'order': d.draft.purchaseOrder,
    'reference': d.draft.buyerReference,
    'revision': d.revision,
    'lines': d.draft.linesWire(),
  };
}

/// Makes the sales draft and, with a supplier, the supplier bill of [e].
Future<void> _bill(Ref ref, String w, _Row project, _Row e) async {
  final timed = e['kind'] == 'Time';
  final quantity = timed ? (e['minutes'] as int) / 60 : 1;
  final description = '${project["title"]} · ${e["label"]}';
  final day = DateTime.parse(e['day'] as String);
  if (e['invoice'] == null && e['kind'] != 'Purchase') {
    final saved = await ref.read(standaloneInvoiceCommandsProvider).saveDraft(
      workspaceId: w,
      draft: StandaloneDraft(
        subjectMemberId: project['customer'] as String,
        serviceDate: day,
        dueOn: day,
        lines: [
          StandaloneLine(
            description: description,
            quantity: quantity.toStringAsFixed(6),
            unitCode: timed ? 'hour' : 'piece',
            unitLabel: timed ? 'h' : 'pc',
            unEceCode: timed ? 'HUR' : 'C62',
            unitPrice: (e['sell'] as num).toStringAsFixed(2),
          ),
        ],
      ),
    );
    e['invoice'] = saved.draftId;
  }
  if (e['supplier'] != null && e['bill'] == null) {
    e['bill'] = await ref.read(purchaseRepositoryProvider).saveDraft(
      w,
      e['id'] as String,
      PurchaseBillDraft(
        grossCents: ((e['cost'] as num) * quantity * 100).round(),
        supplierId: e['supplier'] as String,
        description: description,
      ),
    );
  }
}
