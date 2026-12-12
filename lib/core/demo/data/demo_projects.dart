// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../../features/money/providers/purchase_providers.dart';
import '../../../features/money/providers/standalone_invoice_providers.dart';
import '../../../features/projects/project_store.dart';
import 'money/demo_standalone_invoice_commands.dart';

/// Lives only for this demo scope. Both documents use the same repositories as Money.
ProjectCommand demoProjects(Ref ref) {
  final books =
      <String, ({List<ProjectRow> projects, List<ProjectRow> entries})>{};
  return (w, op, data) async {
    final book = books.putIfAbsent(
      w,
      () => (projects: <ProjectRow>[], entries: <ProjectRow>[]),
    );
    if (op == 'list')
      return {'projects': book.projects, 'entries': book.entries};
    if (op == 'create') {
      book.projects.add(data);
      return {};
    }
    final project = book.projects.singleWhere(
      (p) => p['id'] == data['project'],
    );
    if (op == 'add' || op == 'convert') {
      final day = data['day'] as String;
      if (day.compareTo(project['starts'] as String) < 0 ||
          project['ends'] != null &&
              day.compareTo(project['ends'] as String) > 0)
        throw StateError('Outside project dates');
      if (op == 'convert') {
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
      return {};
    }
    final e = book.entries.singleWhere((r) => r['id'] == data['id']);
    if (op == 'remove' && e['invoice'] == null && e['bill'] == null) {
      book.entries.remove(e);
      return {};
    }
    final commands = ref.read(standaloneInvoiceCommandsProvider);
    if (op == 'draft' && commands is DemoStandaloneInvoiceCommands) {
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
    if (op != 'bill') throw StateError('Unknown action');
    final timed = e['kind'] == 'Time';
    final quantity = timed ? (e['minutes'] as int) / 60 : 1;
    final description = '${project["title"]} · ${e["label"]}';
    final day = DateTime.parse(e['day'] as String);
    final purchases = ref.read(purchaseRepositoryProvider);
    if (e['invoice'] == null && e['kind'] != 'Purchase') {
      final saved = await commands.saveDraft(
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
      e['bill'] = await purchases.saveDraft(
        w,
        e['id'] as String,
        PurchaseBillDraft(
          grossCents: ((e['cost'] as num) * quantity * 100).round(),
          supplierId: e['supplier'] as String,
          description: description,
        ),
      );
    }
    return {};
  };
}
