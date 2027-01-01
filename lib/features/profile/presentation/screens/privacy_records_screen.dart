// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- Master data › Retention policies and Master data › Data stores: what the business keeps on record about its own processing.
// The owner adds a policy (a period and its basis) or a store (a purpose and the policy it follows), changes one, retires one and brings it
// back. Nothing is deleted: a privacy notice, a store or a retention hold that named a policy keeps naming it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/privacy_records.dart';
import '../../providers/profile_providers.dart';
import '../widgets/privacy_notice_view.dart' show retentionPeriodText;

/// The two records the page keeps.
enum PrivacyRecordKind { policies, stores }

/// What the refusal of a change says.
String _problemText(AppLocalizations l10n, PrivacyRecordProblem problem) => switch (problem) {
  PrivacyRecordProblem.name => l10n.privacyRecordNameInvalid,
  PrivacyRecordProblem.period => l10n.privacyRecordPeriodInvalid,
  PrivacyRecordProblem.text => l10n.privacyRecordTextInvalid,
  PrivacyRecordProblem.policy => l10n.privacyRecordPolicyInvalid,
  PrivacyRecordProblem.failed => l10n.privacyRecordSaveFailed,
};

class PrivacyRecordsScreen extends ConsumerWidget {
  const PrivacyRecordsScreen({super.key, required this.kind, required this.workspaceId});

  final PrivacyRecordKind kind;

  /// The current business; null until it is known (the route reads it).
  final String? workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final ws = workspaceId;
    final policies = kind == PrivacyRecordKind.policies;
    final title = policies ? l10n.retentionPoliciesTitle : l10n.dataStoresTitle;
    // #4795 slice 3 -- a Records page: the records in a table, the worded "Add" in the bar
    return MasterListPage(
      title: title,
      intro: policies ? l10n.retentionPoliciesSubtitle : l10n.dataStoresSubtitle,
      create: ListNew(
        key: ValueKey('privacy-${kind.name}-add'),
        label: policies ? l10n.retentionPolicyAdd : l10n.dataStoreAdd,
        onPressed: ws == null
            ? null
            : () => policies ? _Editor.policy(context, ref, ws, null) : _Editor.store(context, ref, ws, null),
      ),
      actions: [HelpDot(title, anchor: HelpAnchor.settingsPrivacyRecords)],
      table: ws == null
          ? const LoadingView()
          : policies
          ? _PolicyList(workspaceId: ws)
          : _StoreList(workspaceId: ws),
    );
  }
}

const _fName = 'name';
const _fPeriod = 'period';
const _fText = 'text';

/// What the page does: the sheet of a record, and what the server refused of a change.
abstract final class _Editor {
  static void refresh(WidgetRef ref, String workspaceId) => ref
    ..invalidate(retentionPoliciesProvider(workspaceId))
    ..invalidate(privacyDataStoresProvider(workspaceId));

  static Future<void> done(BuildContext context, WidgetRef ref, String workspaceId, PrivacyRecordProblem? problem) async {
    refresh(ref, workspaceId);
    if (problem != null && context.mounted) AppSnack.error(context, _problemText(context.l10n, problem));
  }

  static Future<void> policy(BuildContext context, WidgetRef ref, String workspaceId, RetentionPolicy? policy) async {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    final fields = FormControllers({
      _fName: policy?.name ?? '',
      _fPeriod: policy?.periodMonths?.toString() ?? '',
      _fText: policy?.basis ?? '',
    });
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: policy == null ? l10n.retentionPolicyNewTitle : l10n.retentionPolicyEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('privacy-policy-save'),
        onDispose: fields.dispose,
        onSubmit: () async {
          final problem = await commands.savePolicy(
            workspaceId,
            id: policy?.id,
            name: fields.text(_fName),
            periodText: fields.text(_fPeriod),
            basis: fields.text(_fText),
          );
          refresh(ref, workspaceId);
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          AppTextField(key: const ValueKey('privacy-policy-name'), controller: fields[_fName], label: l10n.servicesName, maxLength: maxPrivacyRecordName),
          const FormGap(),
          AppTextField(
            key: const ValueKey('privacy-policy-period'),
            controller: fields[_fPeriod],
            label: l10n.retentionPolicyPeriod,
            helper: l10n.retentionPolicyPeriodHint,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const FormGap(),
          AppTextField(key: const ValueKey('privacy-policy-basis'), controller: fields[_fText], label: l10n.retentionPolicyBasis, maxLength: maxPrivacyRecordText, maxLines: 3),
        ],
      ),
    );
  }

  static Future<void> store(BuildContext context, WidgetRef ref, String workspaceId, PrivacyDataStore? store) async {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    final all = ref.read(retentionPoliciesProvider(workspaceId)).value ?? const <RetentionPolicy>[]; // empty-ok: the list on screen read them; unread, none is offered and a store keeps its own
    final fields = FormControllers({_fName: store?.name ?? '', _fText: store?.purpose ?? ''});
    var policyId = store?.policyId;
    // the active policies, and the one the store already names even when it was retired since
    final offered = [for (final p in all) if (!p.retired || p.id == policyId) p];
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: store == null ? l10n.dataStoreNewTitle : l10n.dataStoreEditTitle,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('privacy-store-save'),
        onDispose: fields.dispose,
        onSubmit: () async {
          final problem = await commands.saveStore(
            workspaceId,
            id: store?.id,
            name: fields.text(_fName),
            purpose: fields.text(_fText),
            policyId: policyId,
          );
          refresh(ref, workspaceId);
          return problem == null ? null : _problemText(l10n, problem);
        },
        builder: (context, refresh) => [
          AppTextField(key: const ValueKey('privacy-store-name'), controller: fields[_fName], label: l10n.servicesName, maxLength: maxPrivacyRecordName),
          const FormGap(),
          AppTextField(key: const ValueKey('privacy-store-purpose'), controller: fields[_fText], label: l10n.dataStorePurpose, maxLength: maxPrivacyRecordText, maxLines: 3),
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('privacy-store-policy'),
            label: l10n.privacyRetentionPolicyField,
            value: policyId ?? '',
            items: [('', l10n.privacyRetentionPolicyNone), for (final p in offered) (p.id, p.name)],
            onChanged: (v) {
              policyId = (v == null || v.isEmpty) ? null : v;
              refresh();
            },
          ),
        ],
      ),
    );
  }
}

/// How a kind of record reads in the table: its read, its two facts beside its name, and its changes.
@immutable
class _Shape<T> {
  const _Shape({required this.read, required this.idName, required this.facts, required this.changes});

  final AsyncValue<List<T>> read;
  final (String, String, bool) Function(T row) idName;

  /// The two columns after the name: their words, and each row's value.
  final List<(String, String Function(T row))> facts;

  /// Opens a record, retires or brings one back, reads them again.
  final ({void Function(T row) open, Future<PrivacyRecordProblem?> Function(T row, {required bool retired}) retire, VoidCallback retry})
  changes;
}

/// The records of [shape] as a records table, the retired after those in use.
class _Records<T> extends ConsumerWidget {
  const _Records({required this.workspaceId, required this.shape, required this.empty});

  final String workspaceId;
  final _Shape<T> shape;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    String id(T r) => shape.idName(r).$1;
    String name(T r) => shape.idName(r).$2;
    bool retired(T r) => shape.idName(r).$3;
    final all = shape.read.recordRows;
    final rows = [for (final r in all) if (!retired(r)) r, for (final r in all) if (retired(r)) r];
    Future<void> retire(T r, {required bool retired}) async {
      final problem = await shape.changes.retire(r, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    List<RecordAction<T>> actions(T r) => retireActions<T>(l10n, retired: retired(r), run: retire);
    return RecordsTable<T>(
      tableId: 'privacy-records',
      rows: rows,
      state: shape.read.recordsState,
      error: shape.read.error,
      onRetry: shape.changes.retry,
      keyOf: id,
      nameOf: name,
      searchText: (r) => [name(r), for (final (_, of) in shape.facts) of(r)].join(' '),
      onOpen: (r) {
        if (!retired(r)) shape.changes.open(r);
      },
      empty: Center(child: Text(empty, key: const ValueKey('privacy-records-none'))),
      chips: retiredChips(l10n, retired),
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.servicesName,
          flex: 3,
          hideable: false,
          sortKey: name,
          cell: (_, r) => Text(name(r), key: ValueKey('privacy-record-open-${id(r)}'), overflow: TextOverflow.ellipsis),
        ),
        for (final (i, (label, of)) in shape.facts.indexed)
          RecordColumn(id: 'fact-$i', label: label, flex: 3, cell: (_, r) => Text(of(r), overflow: TextOverflow.ellipsis)),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          kind: RecordColumnKind.state,
          rank: 0,
          staysBeside: false,
          cell: (_, r) => Text(retired(r) ? l10n.expenseCategoryRetiredMark : ''),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, r) => RecordCard<T>(
        key: ValueKey('privacy-record-open-${id(r)}'),
        row: r,
        title: name(r),
        subtitle: retired(r) ? l10n.expenseCategoryRetiredMark : [for (final (_, of) in shape.facts) of(r)].join(' · '),
        actions: actions(r),
        keyOf: (a) => ValueKey('privacy-record-${a.id}-${id(r)}'),
      ),
    );
  }
}

class _PolicyList extends ConsumerWidget {
  const _PolicyList({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    return _Records<RetentionPolicy>(
      workspaceId: workspaceId,
      empty: l10n.retentionPoliciesEmpty,
      shape: _Shape(
        read: ref.watch(retentionPoliciesProvider(workspaceId)),
        idName: (p) => (p.id, p.name, p.retired),
        facts: [
          (l10n.retentionPolicyPeriod, (p) => retentionPeriodText(l10n, p.periodMonths)),
          (l10n.retentionPolicyBasis, (p) => p.basis),
        ],
        changes: (
          open: (p) => unawaited(_Editor.policy(context, ref, workspaceId, p)),
          retire: (p, {required retired}) => commands.setPolicyRetired(workspaceId, p.id, retired: retired),
          retry: () => _Editor.refresh(ref, workspaceId),
        ),
      ),
    );
  }
}

class _StoreList extends ConsumerWidget {
  const _StoreList({required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    // the policies name a store's; unread, a store reads as naming none until they are
    final names = {
      for (final p in ref.watch(retentionPoliciesProvider(workspaceId)).value ?? const <RetentionPolicy>[]) // empty-ok: names only
        p.id: p.name,
    };
    return _Records<PrivacyDataStore>(
      workspaceId: workspaceId,
      empty: l10n.dataStoresEmpty,
      shape: _Shape(
        read: ref.watch(privacyDataStoresProvider(workspaceId)),
        idName: (s) => (s.id, s.name, s.retired),
        facts: [
          (l10n.dataStorePurpose, (s) => s.purpose),
          (l10n.privacyRetentionPolicyField, (s) => names[s.policyId] ?? l10n.privacyRetentionPolicyNone),
        ],
        changes: (
          open: (s) => unawaited(_Editor.store(context, ref, workspaceId, s)),
          retire: (s, {required retired}) => commands.setStoreRetired(workspaceId, s.id, retired: retired),
          retry: () => _Editor.refresh(ref, workspaceId),
        ),
      ),
    );
  }
}
