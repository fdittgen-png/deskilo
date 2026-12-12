// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/demo/presentation/demo_environment.dart';
import '../../core/format/amount_input.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/ids/request_id.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/time/clock.dart';
import '../../features/money/domain/purchase_draft.dart';
import '../../features/money/domain/standalone_invoice.dart';
import '../../features/money/presentation/standalone/previewed_document_card.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/credit_providers.dart';
import '../../features/money/providers/purchase_providers.dart';
import '../../features/money/providers/standalone_invoice_providers.dart';
import '../../features/money/providers/supplier_providers.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/sessions/providers/session_booking_providers.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';

part 'activity_strip.dart';
part 'project_form.dart';
part 'project_store.dart';
part 'project_words.dart';

typedef _Row = Map<String, dynamic>;
typedef _Scope = ({String id, bool demo});

List<_Row> _rows(dynamic value) => (value as List).cast<_Row>();
_Row _data(_Row project) => project['data'] as _Row;
List<_Row> _entries(_Row project) => _rows(_data(project)['entries']);
_Row _docs(_Row p) => p['documents'] as _Row;
String _dayLabel(BuildContext c, String day) =>
    DateFormat.yMMMd(Localizations.localeOf(c).toLanguageTag()).format(DateTime.parse(day));
String _time(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

bool _allowed(WidgetRef ref) {
  final rights = ref.watch(myPermissionsProvider);
  return rights.contains(WorkspacePermission.manageBilling) &&
      rights.contains(WorkspacePermission.issueInvoices) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing);
}

class ProjectEntry extends ConsumerWidget {
  const ProjectEntry({super.key, this.day, this.compact = false});
  final DateTime? day;
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_allowed(ref)) return const SizedBox.shrink();
    final w = ref.watch(currentWorkspaceProvider).value;
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
    if (w == null || calendar == null) return const SizedBox.shrink();
    final scope = (id: w.id, demo: DemoEnvironment.maybeOf(context) != null);
    final date = day ?? calendar.dateOf(ref.watch(clockProvider).now());
    final all = ref.watch(_projects(scope));
    final today = [
      for (final p in all.value ?? const <_Row>[])
        for (final e in _entries(p))
          if (e['visible'] == true && e['day'] == isoDay(date)) (p: p, e: e),
    ];
    today.sort((a, b) => (a.e['start'] as int).compareTo(b.e['start'] as int));
    void open({_Row? project, bool add = false}) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _Projects(
            scope: scope,
            day: date,
            initial: project?['id'] as String?,
            add: add,
            currency: w.currencyCode,
          ),
        ),
      );
    }

    final t = _words(context);
    if (!compact)
      return Card(
        child: ListTile(
          leading: const Icon(Icons.work_outline),
          title: Text(t('Projects')),
          subtitle: Text(t('Time · sales · purchases')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open(),
        ),
      );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(icon: const Icon(Icons.work_outline), label: Text(t('Projects')), onPressed: () => open()),
        IconButton(tooltip: t('New activity'), icon: const Icon(Icons.add_task), onPressed: () => open(add: true)),
        for (final a in today)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ActionChip(
              label: Text('${_time(a.e['start'] as int)}  ${a.e['name']} · ${_data(a.p)['name']}'),
              onPressed: () => open(project: a.p),
            ),
          ),
      ],
    );
  }
}

class _Projects extends ConsumerStatefulWidget {
  const _Projects({required this.scope, required this.currency, required this.day, this.initial, required this.add});
  final _Scope scope;
  final String currency;
  final DateTime day;
  final String? initial;
  final bool add;
  @override
  ConsumerState<_Projects> createState() => _ProjectsState();
}

class _ProjectsState extends ConsumerState<_Projects> {
  late String? selected = widget.initial;
  bool busy = false;
  String? error;
  _Scope get scope => widget.scope;
  String money(int amount) => ref.read(appFormatProvider).money(amount, currency: widget.currency);
  @override
  void initState() {
    super.initState();
    if (widget.add)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addFromCalendar();
      });
  }

  Future<void> _addFromCalendar() async {
    final list = await ref.read(_projects(scope).future).onError((_, _) => <_Row>[]);
    if (!mounted) return;
    if (list.isEmpty) {
      await edit(null);
      return;
    }
    final p = await showDialog<_Row>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(_words(c)('Projects')),
        children: [
          for (final row in list)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, row), child: Text(_data(row)['name'] as String)),
        ],
      ),
    );
    if (p != null && mounted) {
      setState(() => selected = p['id'] as String);
      await edit(p, activity: true);
    }
  }

  Future<void> edit(_Row? p, {bool activity = false, _Row? old}) async {
    final form = await showDialog<_Row>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProjectForm(
        project: p,
        day: widget.day,
        scope: scope,
        currency: widget.currency,
        activity: activity,
        old: old,
      ),
    );
    if (!mounted || form == null) return;
    final row =
        p ??
        <String, dynamic>{
          'id': newRequestId(),
          'revision': 0,
          'documents': <String, dynamic>{},
          'data': {'entries': <_Row>[]},
        };
    final data = _data(row);
    final updated = activity
        ? {
            ...data,
            'entries': [
              for (final e in _entries(row))
                if (e['id'] != form['id']) e,
              form,
            ],
          }
        : {...data, ...form};
    await change({...row, 'data': updated}, 'save');
  }

  Future<void> change(_Row p, String action, [_Row? e]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (action == 'issue') {
        final doc = _docs(p)[e!['id']] as _Row;
        final preview = await ref
            .read(standaloneInvoiceCommandsProvider)
            .preview(workspaceId: scope.id, draftId: doc['draft'] as String, revision: doc['version'] as int);
        if (!mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(_words(c)('Review invoice')),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 550,
                child: preview.ready ? PreviewedDocumentCard(preview: preview) : Text(preview.missing.join(', ')),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
              if (preview.ready)
                FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(_words(c)('Issue invoice'))),
            ],
          ),
        );
        if (!mounted || ok != true) return;
      }
      await _write(ref, scope, p, action, e);
      if (mounted) {
        selected = p['id'] as String;
        ref.invalidate(_projects(scope));
        ref.invalidate(purchasesProvider);
      }
    } catch (ex) {
      if (mounted) setState(() => error = '${_words(context)('Could not save')} · $ex');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _words(context);
    if (!_allowed(ref) || ref.watch(currentWorkspaceProvider).value?.id != scope.id) return Scaffold(appBar: AppBar());
    final list = ref.watch(_projects(scope));
    final project = list.value?.where((p) => p['id'] == selected).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Projects')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
            onPressed: () => ref.invalidate(_projects(scope)),
          ),
          IconButton(
            icon: const Icon(Icons.create_new_folder_outlined),
            tooltip: t('New project'),
            onPressed: busy ? null : () => edit(null),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              children: [
                if (busy || list.isLoading) const LinearProgressIndicator(),
                if (error != null || list.hasError)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      error ?? t('Projects unavailable'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: busy,
                    child: LayoutBuilder(
                      builder: (c, b) {
                        final wide = b.maxWidth >= 820;
                        final index = ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            FilledButton.icon(
                              onPressed: () => edit(null),
                              icon: const Icon(Icons.add),
                              label: Text(t('New project')),
                            ),
                            const SizedBox(height: 12),
                            for (final p in list.value ?? const <_Row>[])
                              Card(
                                color: p == project ? Theme.of(c).colorScheme.secondaryContainer : null,
                                child: ListTile(
                                  title: Text(_data(p)['name'] as String),
                                  subtitle: Text("${_data(p)['category']} · ${_data(p)['client']}"),
                                  onTap: () => setState(() => selected = p['id'] as String),
                                ),
                              ),
                          ],
                        );
                        final details = project == null
                            ? Center(
                                child: Icon(
                                  Icons.work_outline,
                                  size: 80,
                                  color: Theme.of(c).colorScheme.outlineVariant,
                                ),
                              )
                            : ListView(
                                key: ValueKey(selected),
                                padding: const EdgeInsets.all(16),
                                children: [
                                  if (!wide)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: BackButton(onPressed: () => setState(() => selected = null)),
                                    ),
                                  ...detail(project, t),
                                ],
                              );
                        return wide
                            ? Row(
                                children: [
                                  SizedBox(width: 300, child: index),
                                  const VerticalDivider(),
                                  Expanded(child: details),
                                ],
                              )
                            : project == null
                            ? index
                            : details;
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> detail(_Row p, String Function(String) t) {
    final data = _data(p);
    final entries = [..._entries(p)]
      ..sort((a, b) => "${a['day']}${_time(a['start'] as int)}".compareTo("${b['day']}${_time(b['start'] as int)}"));
    int total(String key) => entries.fold<int>(0, (s, e) => s + (e[key] as int));
    final budget = data['budget'] as int;
    final minutes = entries.where((e) => e['kind'] == 'Time').fold<int>(0, (s, e) => s + (e['minutes'] as int));
    final cap = data['hours'] as int;
    final colors = Theme.of(context).colorScheme;
    final nav = GoRouter.of(context);
    void go(String path) {
      Navigator.pop(context);
      nav.push(path);
    }

    return [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(data['name'] as String, style: Theme.of(context).textTheme.headlineSmall),
        subtitle: Text("${data['client']} · ${data['category']}\n${data['from']} → ${data['end'] ?? '…'}"),
        trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => edit(p)),
      ),
      Card(
        color: colors.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "${t('Sales')}  ${money(total('price'))}   ·   ${t('Costs')}  ${money(total('cost'))}",
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text("${(minutes / 60).toStringAsFixed(2)} h ${cap > 0 ? '/ $cap h' : ''}"),
              if (budget > 0) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: (total('price') / budget).clamp(0, 1).toDouble()),
                Text("${t('Budget remaining')}  ${money(budget - total('price'))}"),
              ],
              if ((cap > 0 && minutes > cap * 60) || (budget > 0 && total('price') > budget))
                Text(t('Limit exceeded'), style: TextStyle(color: colors.error)),
            ],
          ),
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => edit(p, activity: true),
            icon: const Icon(Icons.add),
            label: Text(t('New activity')),
          ),
          TextButton.icon(
            onPressed: () => go('/calendar?day=${isoDay(widget.day)}'),
            icon: const Icon(Icons.calendar_today),
            label: Text(t('Calendar')),
          ),
        ],
      ),
      for (final e in entries)
        Builder(
          builder: (c) {
            final doc = _docs(p)[e['id']] as _Row?;
            final cost = e['cost'] as int;
            final price = e['price'] as int;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("${e['name']} · ${e['type']}", style: Theme.of(c).textTheme.titleMedium),
                    Text("${_dayLabel(c, e['day'] as String)}  ${_time(e['start'] as int)} · ${e['minutes']} min"),
                    if (e['business'] != null) Text(e['business'] as String),
                    Text("${money(price)}${cost > 0 ? ' · ${t('Costs')} ${money(cost)}' : ''}"),
                    Wrap(
                      spacing: 6,
                      children: [
                        if (doc == null)
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => edit(p, activity: true, old: e),
                          ),
                        if (e['visible'] == true)
                          IconButton(icon: const Icon(Icons.event), onPressed: () => go("/calendar?day=${e['day']}")),
                        if (e['room'] != null)
                          TextButton.icon(
                            icon: const Icon(Icons.meeting_room_outlined),
                            label: Text(e['room'] as String),
                            onPressed: () => go("/reserve?day=${e['day']}&resource=${e['resource']}"),
                          ),
                        if (doc == null && (price > 0 || cost > 0))
                          OutlinedButton(onPressed: () => change(p, 'prepare', e), child: Text(t('Prepare drafts'))),
                        if (doc?['purchase'] != null)
                          TextButton(
                            onPressed: () => go("/money/purchases/doc/${doc!['purchase']}"),
                            child: Text(t('Supplier bill')),
                          ),
                        if (doc?['invoice'] != null)
                          TextButton(onPressed: () => go("/invoices/${doc!['invoice']}"), child: Text(t('Invoice')))
                        else if (doc?['draft'] != null)
                          FilledButton(onPressed: () => change(p, 'issue', e), child: Text(t('Review invoice'))),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ];
  }
}
