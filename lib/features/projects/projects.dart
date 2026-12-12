// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/ids/request_id.dart';
import '../money/presentation/invoicing/invoicing_customer_actions.dart'
    show invoicesPath;
import '../money/presentation/screens/purchases_desk.dart' show purchaseDocPath;
import '../money/providers/purchase_providers.dart';
import '../workspace/domain/workspace_feature.dart';
import '../workspace/domain/workspace_permission.dart';
import '../../core/time/clock.dart';
import '../../core/time/workspace_time.dart';
import '../money/providers/billing_customer_providers.dart';
import '../money/providers/supplier_providers.dart';
import '../money/presentation/standalone/standalone_invoice_screen.dart';

import '../workspace/providers/workspace_providers.dart';

typedef _Row = Map<String, dynamic>;
String _date(DateTime d) => d.toIso8601String().substring(0, 10);
List<_Row> _rows(_Row data, String key) => (data[key] as List).cast<_Row>();
final _projects = FutureProvider.autoDispose.family<_Row, String>(
  (ref, w) async => await ref
      .watch(selectedWorkspaceClientProvider)
      .rpc<_Row>(
        'project_work_v1',
        params: {'w': w, 'op': 'list', 'data': <String, Object?>{}},
      ),
);

class ProjectButton extends ConsumerWidget {
  const ProjectButton({super.key, this.day});
  final DateTime? day;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(currentWorkspaceProvider).value;
    if (w == null ||
        !ref
            .watch(myPermissionsProvider)
            .contains(WorkspacePermission.issueInvoices) ||
        !ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.standaloneInvoicing))
      return const SizedBox.shrink();
    final source = day == null ? null : ref.watch(_projects(w.id));
    final events = source?.value == null
        ? <_Row>[]
        : _rows(source!.value!, 'entries')
              .where((e) => e['at_time'] != null && e['day'] == _date(day!))
              .toList();
    return TextButton.icon(
      icon: const Icon(Icons.work_outline),
      label: Text(
        events.isEmpty
            ? 'Projects'
            : events.map((e) => '${_clock(e)} ${e["label"]}').join(' · '),
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => _Projects(w.id, day))),
    );
  }
}

String _clock(_Row e) => e['at_time'] == null
    ? ''
    : WorkspaceTime.wall(
        DateTime.parse(e['at_time'] as String),
      ).toString().substring(11, 16);

class _Projects extends ConsumerStatefulWidget {
  const _Projects(this.w, this.day);
  final String w;
  final DateTime? day;
  @override
  ConsumerState<_Projects> createState() => _State();
}

class _State extends ConsumerState<_Projects> {
  String? active;
  bool busy = false;
  String get w => widget.w;
  DateTime get today => WorkspaceTime.dateOf(ref.read(clockProvider).now());
  Future<void> run(String op, _Row data) async {
    if (busy || ref.read(currentWorkspaceProvider).value?.id != w) return;
    setState(() => busy = true);
    try {
      final result = await ref
          .read(selectedWorkspaceClientProvider)
          .rpc<_Row>(
            'project_work_v1',
            params: {'w': w, 'op': op, 'data': data},
          );
      if (!mounted || ref.read(currentWorkspaceProvider).value?.id != w) return;
      if (op == 'draft' && result['issued'] != null) {
        await context.push<void>('$invoicesPath/${result["issued"]}');
      } else if (op == 'draft') {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StandaloneInvoiceScreen(projectDraft: result),
          ),
        );
      } else {
        if (op == 'bill') ref.invalidate(purchasesProvider(w));
        if (op == 'create') active = data['id'] as String;
        ref.invalidate(_projects(w));
      }
    } on Object catch (error, stack) {
      debugPrint('Project $op failed: $error\n$stack');
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              op == 'draft'
                  ? 'Draft unavailable. Check issued invoices.'
                  : 'Could not confirm changes. Check dates, permissions and rates, then refresh.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final space = ref.watch(currentWorkspaceProvider).value;
    if (space?.id != w)
      return const Scaffold(body: Center(child: BackButton()));
    final customers = ref.watch(billingCustomersProvider(w));
    final vendors = ref.watch(suppliersProvider(w));
    final names = {
      for (final c in customers.value ?? const <Never>[])
        if (!c.archived) c.subjectId: c.displayName,
    };
    final suppliers = {
      for (final s in vendors.value ?? const <Never>[])
        if (s.isActive) s.id: s.name,
    };
    final read = ref.watch(_projects(w));
    return Scaffold(
      appBar: AppBar(
        title: Text('Projects · ${space!.currencyCode}'),
        actions: [
          IconButton(
            onPressed: () => ref.invalidate(_projects(w)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: read.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(
              child: Text(
                'Projects unavailable. Check the workspace update and invoice access.',
              ),
            ),
            data: (book) {
              final projects = _rows(book, 'projects');
              final items = _rows(book, 'entries');
              final p = projects.where((r) => r['id'] == active).firstOrNull;
              final entries = items
                  .where((e) => e['project'] == active)
                  .toList();
              Future<void> add(String kind, [_Row? event]) async {
                final row = await showDialog<_Row>(
                  context: context,
                  builder: (_) => _Editor(
                    kind,
                    p != null &&
                            (kind == 'Partner' ||
                                _date(
                                      widget.day ?? today,
                                    ).compareTo(p['starts'] as String) <
                                    0)
                        ? DateTime.parse(p['starts'] as String)
                        : widget.day ?? today,
                    names,
                    suppliers,
                    projects,
                    active,
                    entries,
                    event,
                  ),
                );
                if (row != null && mounted)
                  await run(
                    event != null
                        ? 'convert'
                        : kind == 'Project'
                        ? 'create'
                        : 'add',
                    row,
                  );
              }

              final time = entries
                  .where((e) => e['kind'] == 'Time')
                  .fold<int>(0, (n, e) => n + (e['minutes'] as int));
              final total = entries.fold<num>(
                0,
                (n, e) =>
                    n +
                    ((e['sell'] as num?) ?? 0) *
                        (e['kind'] == 'Time' ? (e['minutes'] as int) / 60 : 1),
              );
              return AbsorbPointer(
                absorbing: busy,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (customers.hasError || vendors.hasError)
                      const Text('Some contacts could not be loaded.'),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => add('Project'),
                          icon: const Icon(Icons.add),
                          label: const Text('New project'),
                        ),
                        OutlinedButton(
                          onPressed: () => add('Event'),
                          child: const Text('Schedule event'),
                        ),
                        if (p != null)
                          TextButton(
                            onPressed: () => setState(() => active = null),
                            child: const Text('All projects'),
                          ),
                      ],
                    ),
                    if (p == null) ...[
                      for (final r in projects)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.folder_outlined),
                            title: Text(r['title'] as String),
                            subtitle: Text(
                              '${r["category"]} · ${names[r["customer"]] ?? "—"} · ${r["starts"]} → ${r["ends"] ?? "…"}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                setState(() => active = r['id'] as String),
                          ),
                        ),
                      if (widget.day != null)
                        for (final e in items.where(
                          (r) =>
                              r['day'] == _date(widget.day!) &&
                              r['at_time'] != null,
                        ))
                          ListTile(
                            leading: Text(_clock(e)),
                            title: Text(e['label'] as String),
                            onTap: () =>
                                setState(() => active = e['project'] as String),
                          ),
                    ] else ...[
                      const SizedBox(height: 18),
                      Text(
                        p['title'] as String,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        '${names[p["customer"]] ?? "—"} · ${p["category"]} · ${p["starts"]} → ${p["ends"] ?? "…"}',
                      ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Time ${(time / 60).toStringAsFixed(2)} / ${p["hours"] ?? "∞"} h     Net sales ${total.toStringAsFixed(2)} / ${p["budget"] ?? "∞"}',
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final k in [
                            'Time',
                            'Sale',
                            'Purchase',
                            'Partner',
                          ])
                            ActionChip(
                              label: Text('+ $k'),
                              onPressed: () => add(k),
                            ),
                        ],
                      ),
                      for (final e in entries)
                        Card(
                          child: Column(
                            children: [
                              ListTile(
                                title: Text('${e["kind"]} · ${e["label"]}'),
                                subtitle: Text(
                                  '${e["day"]} ${_clock(e)} · ${e["minutes"]} min  ${suppliers[e["supplier"]] ?? ""}\nNet sale ${e["sell"] ?? "—"} · Gross cost ${e["cost"] ?? "—"}',
                                ),
                              ),
                              Wrap(
                                children: [
                                  if (e['invoice'] != null)
                                    TextButton(
                                      onPressed: () => run('draft', e),
                                      child: const Text('Review invoice'),
                                    ),
                                  if (e['bill'] != null)
                                    TextButton(
                                      onPressed: () => context.push(
                                        '$purchaseDocPath/${e["bill"]}',
                                      ),
                                      child: const Text('Review supplier bill'),
                                    ),
                                  if (e['invoice'] == null &&
                                      e['bill'] == null) ...[
                                    if (e['kind'] == 'Event')
                                      TextButton(
                                        onPressed: () => add('Time', e),
                                        child: const Text(
                                          'Log as billable time',
                                        ),
                                      ),
                                    if (e['kind'] != 'Partner' &&
                                        e['kind'] != 'Event')
                                      FilledButton.tonal(
                                        onPressed: () => run('bill', e),
                                        child: Text(
                                          e['supplier'] != null &&
                                                  e['kind'] != 'Purchase'
                                              ? 'Create both drafts'
                                              : 'Create draft',
                                        ),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () async {
                                        if (await showDialog<bool>(
                                                  context: context,
                                                  builder: (c) => AlertDialog(
                                                    title: const Text(
                                                      'Remove this entry?',
                                                    ),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              c,
                                                              true,
                                                            ),
                                                        child: const Text(
                                                          'Remove',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ) ==
                                                true &&
                                            mounted)
                                          await run('remove', e);
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor(
    this.kind,
    this.day,
    this.names,
    this.suppliers,
    this.projects,
    this.active,
    this.entries,
    this.event,
  );
  final _Row? event;
  final String kind;
  final DateTime day;
  final Map<String, String> names, suppliers;
  final List<_Row> projects, entries;
  final String? active;
  @override
  State<_Editor> createState() => _Form();
}

class _Form extends State<_Editor> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  TextEditingController input(String key) =>
      fields.putIfAbsent(key, () => TextEditingController());
  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    if (event == null) return;
    day = DateTime.parse(event['day'] as String);
    at = TimeOfDay.fromDateTime(
      WorkspaceTime.wall(DateTime.parse(event['at_time'] as String)),
    );
    input('minutes').text = event['minutes'].toString();
    input('label').text = event['label'] as String;
  }

  late DateTime day = widget.day;
  DateTime? end;
  TimeOfDay? at;
  late String? project = widget.active;
  String? supplier, customer;
  String unit = 'Hours';
  String get k => widget.kind;
  bool get timed => k == 'Time' || k == 'Event';
  Widget field(
    String key,
    String label, {
    bool optional = false,
    bool money = false,
    bool integer = false,
  }) => TextFormField(
    controller: input(key),
    decoration: InputDecoration(labelText: label),
    keyboardType: money || integer
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    validator: (s) {
      final v = s!.trim().replaceAll(',', '.');
      if (v.isEmpty) return optional ? null : 'Required';
      if (integer && ((int.tryParse(v) ?? 0) <= 0))
        return 'Enter a positive whole number';
      if (money &&
          (!RegExp(r'^\d+([.]\d{1,2})?$').hasMatch(v) || num.parse(v) <= 0))
        return 'Use a positive amount with up to two decimals';
      return null;
    },
  );
  Widget pick(
    String label,
    Map<String, String> values,
    String? selected,
    ValueChanged<String?> changed, {
    bool optional = false,
  }) => DropdownButtonFormField<String>(
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    initialValue: selected,
    items: [
      if (optional) const DropdownMenuItem(value: '', child: Text('Own work')),
      for (final v in values.entries)
        DropdownMenuItem(value: v.key, child: Text(v.value)),
    ],
    onChanged: (v) => setState(() => changed(v == '' ? null : v)),
    validator: (v) => !optional && v == null ? 'Select $label' : null,
  );
  Future<void> choose(bool last) async {
    final d = await showDatePicker(
      context: context,
      initialDate: last ? end ?? day : day,
      firstDate: last ? day : DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (d != null && mounted)
      setState(() {
        if (last) {
          end = d;
        } else {
          day = d;
          end = null;
        }
      });
  }

  void save() {
    if (!form.currentState!.validate()) return;
    String value(String key) => input(key).text.trim();
    String? amount(String key) =>
        value(key).isEmpty ? null : value(key).replaceAll(',', '.');
    final n = int.tryParse(value('duration'));
    DateTime? until = end;
    if (n != null && unit != 'Hours') {
      until = projectEnd(day, n, unit);
    }
    final start = at == null
        ? null
        : WorkspaceTime.at(day.year, day.month, day.day, at!.hour, at!.minute);
    if (k == 'Event' && start == null ||
        start != null &&
            WorkspaceTime.wall(start) !=
                DateTime(day.year, day.month, day.day, at!.hour, at!.minute)) {
      setState(() => timeError = true);
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'id': widget.event?['id'] ?? newRequestId(),
      if (k == 'Project') ...{
        'title': value('label'),
        'category': value('category'),
        'customer': customer,
        'starts': _date(day),
        'ends': until == null ? null : _date(until),
        'hours': unit == 'Hours' ? n : null,
        'budget': amount('budget'),
      } else ...{
        'kind': k,
        'project': project,
        'label': value('label'),
        'day': _date(day),
        'at_time': start?.toUtc().toIso8601String(),
        'minutes': timed ? int.parse(value('minutes')) : 1,
        'supplier': supplier,
        'sell': amount('sell'),
        'cost': supplier == null ? null : amount('cost'),
      },
    });
  }

  bool timeError = false;
  @override
  Widget build(BuildContext context) {
    final hourly = k == 'Time' ? ' / h' : '';
    return AlertDialog(
      title: Text(k),
      content: SizedBox(
        width: 460,
        child: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                field(
                  'label',
                  k == 'Time'
                      ? 'Work type'
                      : k == 'Partner'
                      ? 'Role'
                      : 'Name',
                ),
                if (k == 'Time')
                  Wrap(
                    children: [
                      for (final e in {
                        for (final r in widget.entries.where(
                          (r) => r['kind'] == 'Time',
                        ))
                          r['label']: r,
                      }.values)
                        ActionChip(
                          label: Text('${e["label"]} · ${e["sell"]}/h'),
                          onPressed: () {
                            input('label').text = e['label'] as String;
                            input('sell').text = e['sell'].toString();
                          },
                        ),
                    ],
                  ),
                if (k == 'Project') ...[
                  field('category', 'Category'),
                  pick('Customer', widget.names, customer, (v) => customer = v),
                  field(
                    'budget',
                    'Net sales budget (optional)',
                    optional: true,
                    money: true,
                  ),
                  pick(
                    'Duration unit',
                    {
                      for (final u in ['Hours', 'Days', 'Weeks', 'Months'])
                        u: u,
                    },
                    unit,
                    (v) => unit = v!,
                  ),
                  field(
                    'duration',
                    'Duration (optional)',
                    optional: true,
                    integer: true,
                  ),
                ] else if (k == 'Event')
                  pick(
                    'Project',
                    {
                      for (final p in widget.projects)
                        p['id'] as String: p['title'] as String,
                    },
                    project,
                    (v) => project = v,
                  ),
                if (k != 'Partner')
                  TextButton(
                    onPressed: () => choose(false),
                    child: Text('Date · ${_date(day)}'),
                  ),
                if (k == 'Project')
                  TextButton(
                    onPressed: () => choose(true),
                    child: Text(
                      'End · ${end == null ? "optional (duration takes priority)" : _date(end!)}',
                    ),
                  ),
                if (timed) ...[
                  field('minutes', 'Minutes', integer: true),
                  TextButton(
                    onPressed: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: at ?? const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (t != null && mounted)
                        setState(() {
                          at = t;
                          timeError = false;
                        });
                    },
                    child: Text(
                      at?.format(context) ??
                          (k == 'Time'
                              ? 'Show on calendar (optional)'
                              : 'Choose start time'),
                    ),
                  ),
                  if (timeError) const Text('Choose a valid local time'),
                ],
                if (k == 'Time' || k == 'Sale')
                  field('sell', 'Customer net$hourly', money: true),
                if (k != 'Project' && k != 'Event') ...[
                  pick(
                    'Supplier · Deskilo or external',
                    {
                      for (final s in widget.suppliers.entries)
                        s.key: [
                          s.value,
                          for (final e in widget.entries)
                            if (e['kind'] == 'Partner' &&
                                e['supplier'] == s.key)
                              e['label'],
                        ].join(' · '),
                    },
                    supplier,
                    (v) => supplier = v,
                    optional: k == 'Time' || k == 'Sale',
                  ),
                  if (supplier != null && k != 'Partner')
                    field('cost', 'Supplier gross$hourly', money: true),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: save, child: const Text('Save')),
      ],
    );
  }
}

DateTime projectEnd(DateTime day, int count, String unit) {
  if (unit == 'Months') {
    final last = DateTime(day.year, day.month + count + 1, 0);
    return day.day > last.day
        ? last
        : DateTime(last.year, last.month, day.day - 1);
  }
  return DateTime(
    day.year,
    day.month,
    day.day + count * (unit == 'Weeks' ? 7 : 1) - 1,
  );
}
