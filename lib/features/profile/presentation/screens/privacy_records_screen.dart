// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- Master data › Retention policies and Master data › Data stores: what the business keeps on record about its own processing.
// The owner adds a policy (a period and its basis) or a store (a purpose and the policy it follows), changes one, retires one and brings it
// back. Nothing is deleted: a privacy notice, a store or a retention hold that named a policy keeps naming it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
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
    return Scaffold(
      appBar: AppBar(
        // #4618 -- a page reached by a link has a way back
        leading: PageBackButton.fallback(context),
        title: PageTitle(title),
        actions: [HelpDot(title, anchor: HelpAnchor.settingsPrivacyRecords)],
      ),
      floatingActionButton: ws == null
          ? null
          : FloatingActionButton.extended(
              key: ValueKey('privacy-${kind.name}-add'),
              onPressed: () => policies
                  ? _Editor.policy(context, ref, ws, null)
                  : _Editor.store(context, ref, ws, null),
              icon: const Icon(Icons.add),
              label: Text(policies ? l10n.retentionPolicyAdd : l10n.dataStoreAdd),
            ),
      body: ws == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(policies ? l10n.retentionPoliciesSubtitle : l10n.dataStoresSubtitle),
                      const FormGap(),
                      AsyncReadBody<List<RetentionPolicy>>.part(
                        value: ref.watch(retentionPoliciesProvider(ws)),
                        onRetry: () => ref.invalidate(retentionPoliciesProvider(ws)),
                        data: (all) => policies
                            ? _PolicyList(workspaceId: ws, all: all)
                            : AsyncReadBody<List<PrivacyDataStore>>.part(
                                value: ref.watch(privacyDataStoresProvider(ws)),
                                onRetry: () => ref.invalidate(privacyDataStoresProvider(ws)),
                                data: (stores) => _StoreList(workspaceId: ws, all: stores, policies: all),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

const _fName = 'name';
const _fPeriod = 'period';
const _fText = 'text';

/// What the page does: the sheet of a record, and the changes the cards make.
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
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: policy == null ? l10n.retentionPolicyNewTitle : l10n.retentionPolicyEditTitle,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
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
          AppTextField(
            key: const ValueKey('privacy-policy-period'),
            controller: fields[_fPeriod],
            label: l10n.retentionPolicyPeriod,
            helper: l10n.retentionPolicyPeriodHint,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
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
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: store == null ? l10n.dataStoreNewTitle : l10n.dataStoreEditTitle,
        submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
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
          AppTextField(key: const ValueKey('privacy-store-purpose'), controller: fields[_fText], label: l10n.dataStorePurpose, maxLength: maxPrivacyRecordText, maxLines: 3),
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

/// The active records as cards that open their sheet and retire, the retired ones below with a way back.
class _Records<T> extends ConsumerWidget {
  const _Records({
    required this.workspaceId,
    required this.all,
    required this.idOf,
    required this.retiredOf,
    required this.title,
    required this.subtitle,
    required this.open,
    required this.setRetired,
    required this.empty,
  });

  final String workspaceId;
  final List<T> all;
  final String Function(T) idOf;
  final bool Function(T) retiredOf;
  final String Function(T) title;
  final String Function(T) subtitle;
  final void Function(T) open;
  final Future<PrivacyRecordProblem?> Function(T, {required bool retired}) setRetired;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final active = [for (final r in all) if (!retiredOf(r)) r];
    final retired = [for (final r in all) if (retiredOf(r)) r];
    if (all.isEmpty) return Text(empty, key: const ValueKey('privacy-records-none'));

    Future<void> retire(T r, {required bool retired}) async {
      final problem = await setRetired(r, retired: retired);
      if (context.mounted) await _Editor.done(context, ref, workspaceId, problem);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in active)
          Card(
            key: ValueKey('privacy-record-${idOf(r)}'),
            child: ListTile(
              key: ValueKey('privacy-record-open-${idOf(r)}'),
              title: Text(title(r)),
              subtitle: Text(subtitle(r)),
              onTap: () => open(r),
              trailing: IconButton(
                key: ValueKey('privacy-record-retire-${idOf(r)}'),
                tooltip: l10n.expenseCategoryRetire,
                icon: const Icon(Icons.archive_outlined),
                onPressed: () => retire(r, retired: true),
              ),
            ),
          ),
        if (retired.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.privacyRecordsRetiredSection, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          for (final r in retired)
            Card(
              key: ValueKey('privacy-record-${idOf(r)}'),
              child: ListTile(
                title: Text(title(r)),
                subtitle: Text(l10n.expenseCategoryRetiredMark),
                trailing: TextButton(
                  key: ValueKey('privacy-record-restore-${idOf(r)}'),
                  onPressed: () => retire(r, retired: false),
                  child: Text(l10n.expenseCategoryRestore),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _PolicyList extends ConsumerWidget {
  const _PolicyList({required this.workspaceId, required this.all});

  final String workspaceId;
  final List<RetentionPolicy> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    return _Records<RetentionPolicy>(
      workspaceId: workspaceId,
      all: all,
      idOf: (p) => p.id,
      retiredOf: (p) => p.retired,
      title: (p) => p.name,
      subtitle: (p) => '${retentionPeriodText(l10n, p.periodMonths)} · ${p.basis}',
      open: (p) => _Editor.policy(context, ref, workspaceId, p),
      setRetired: (p, {required retired}) => commands.setPolicyRetired(workspaceId, p.id, retired: retired),
      empty: l10n.retentionPoliciesEmpty,
    );
  }
}

class _StoreList extends ConsumerWidget {
  const _StoreList({required this.workspaceId, required this.all, required this.policies});

  final String workspaceId;
  final List<PrivacyDataStore> all;
  final List<RetentionPolicy> policies;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final commands = ref.read(privacyRecordCommandsProvider);
    final names = {for (final p in policies) p.id: p.name};
    return _Records<PrivacyDataStore>(
      workspaceId: workspaceId,
      all: all,
      idOf: (s) => s.id,
      retiredOf: (s) => s.retired,
      title: (s) => s.name,
      subtitle: (s) => '${s.purpose} · ${names[s.policyId] ?? l10n.privacyRetentionPolicyNone}',
      open: (s) => _Editor.store(context, ref, workspaceId, s),
      setRetired: (s, {required retired}) => commands.setStoreRetired(workspaceId, s.id, retired: retired),
      empty: l10n.dataStoresEmpty,
    );
  }
}
