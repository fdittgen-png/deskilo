// SPDX-License-Identifier: AGPL-3.0-or-later
part of 'projects.dart';

// One store per provider container, discarded on demo reset.
final _sandbox = Provider((ref) => <String, Map<String, _Row>>{});
final _projects = FutureProvider.autoDispose.family<List<_Row>, _Scope>((ref, scope) async {
  if (scope.demo) return ref.watch(_sandbox)[scope.id]?.values.toList() ?? [];
  return await ref.watch(moneyClientProvider).from('work_projects').select().eq('workspace_id', scope.id).order('id');
}, retry: (_, _) => null);

StandaloneLine _line(_Row e) {
  final raw = e['line'] as _Row;
  final unit = raw['unit'] as _Row;
  return StandaloneLine(
    description: raw['description'] as String,
    quantity: raw['quantity'] as String,
    unitCode: unit['code'] as String,
    unitLabel: unit['label'] as String,
    unEceCode: unit['un_ece_code'] as String,
    unitPrice: raw['unit_price'] as String,
  );
}

Future<void> _write(WidgetRef ref, _Scope scope, _Row project, String action, _Row? e) async {
  if (ref.read(currentWorkspaceProvider).value?.id != scope.id) throw StateError('Workspace changed');
  final id = project['id'] as String;
  if (!scope.demo) {
    await ref
        .read(moneyClientProvider)
        .rpc<Object?>(
          'work_project_change_v1',
          params: {
            'p_workspace_id': scope.id,
            'p_id': id,
            'p_revision': project['revision'],
            'p_action': action,
            'p_data': action == 'save' ? _data(project) : null,
            'p_entry': e?['id'],
          },
        );
    return;
  }
  final store = ref.read(_sandbox).putIfAbsent(scope.id, () => {});
  if ((store[id]?['revision'] ?? 0) != project['revision']) throw StateError('Reload project');
  final docs = {..._docs(project)};
  final data = _data(project);
  if (e != null) {
    final key = e['id'] as String;
    final commands = ref.read(standaloneInvoiceCommandsProvider);
    final doc = <String, dynamic>{...?docs[key] as _Row?};
    if (action == 'prepare' && doc.isEmpty) {
      if ((e['cost'] as int) > 0) {
        doc['purchase'] = await ref
            .read(purchaseRepositoryProvider)
            .saveDraft(
              scope.id,
              key,
              PurchaseBillDraft(
                supplierId: e['supplier'] as String,
                description: "${data['name']} / ${e['name']}",
                grossCents: e['cost'] as int,
              ),
            );
      }
      if ((e['price'] as int) > 0) {
        final saved = await commands.saveDraft(
          workspaceId: scope.id,
          draft: StandaloneDraft(
            subjectMemberId: data['customer'] as String,
            serviceDate: DateTime.parse(e['day'] as String),
            dueOn: DateTime.parse(e['due'] as String),
            buyerReference: data['name'] as String,
            lines: [_line(e)],
          ),
        );
        doc['draft'] = saved.draftId;
        doc['version'] = saved.revision;
      }
    } else if (action == 'issue' && doc['invoice'] == null) {
      final result = await commands.issue(
        workspaceId: scope.id,
        draftId: doc['draft'] as String,
        revision: doc['version'] as int,
        requestId: key,
      );
      doc['invoice'] = result.invoiceId;
    }
    docs[key] = doc;
  }
  store[id] = {...project, 'revision': (project['revision'] as int) + 1, 'documents': docs};
}
