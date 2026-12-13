// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the projects door from memory, with Money's own Demo
// repositories for the drafts it makes. It is composed where the app is
// assembled, so the Demo's own files name no projects type.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/demo/data/money/demo_standalone_invoice_commands.dart';
import '../features/money/domain/purchase.dart';
import '../features/money/domain/standalone_invoice.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/money/providers/standalone_invoice_providers.dart';
import '../features/projects/providers/project_providers.dart';

typedef _Book = ({List<ProjectRow> projects, List<ProjectRow> entries});

/// The Demo's projects door, for the Demo scope's overrides.
final List<Override> demoProjectsFromApp = [
  projectCommandProvider.overrideWith(_demoProjects),
];

/// Lives only for this demo scope. Both documents use the same repositories as Money.
ProjectCommand _demoProjects(Ref ref) {
  final books = <String, _Book>{};
  return (w, op, data) async {
    final book = books.putIfAbsent(
      w,
      () => (projects: <ProjectRow>[], entries: <ProjectRow>[]),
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
  ProjectRow project,
  ProjectRow data, {
  required bool converting,
}) {
  final day = data['day'] as String;
  if (day.compareTo(project['starts'] as String) < 0 ||
      project['ends'] != null && day.compareTo(project['ends'] as String) > 0) {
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

ProjectRow _draft(DemoStandaloneInvoiceCommands commands, ProjectRow e) {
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
Future<void> _bill(Ref ref, String w, ProjectRow project, ProjectRow e) async {
  final entryId = e['id'] as String;
  final timed = e['kind'] == 'Time';
  final minutes = timed ? e['minutes'] as int : 60;
  final quantity = minutes / 60;
  final description = '${project["title"]} · ${e["label"]}';
  final day = DateTime.parse(e['day'] as String);
  if (e['invoice'] == null && e['kind'] != 'Purchase') {
    final saved = await ref
        .read(standaloneInvoiceCommandsProvider)
        .saveDraft(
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
    e['bill'] = await ref
        .read(purchaseRepositoryProvider)
        .saveDraft(
          w,
          entryId,
          PurchaseBillDraft(
            grossCents: ((e['cost'] as num) * quantity * 100).round(),
            supplierId: e['supplier'] as String,
            description: description,
          ),
        );
  }
}

/// [minutes] as hours in decimal text with six places, as the server's
/// `round(minutes / 60.0, 6)`.
String _hours(int minutes) {
  final micro = (minutes * 1000000 / 60).round();
  final fraction = (micro % 1000000).toString().padLeft(6, '0');
  return '${micro ~/ 1000000}.$fraction';
}
