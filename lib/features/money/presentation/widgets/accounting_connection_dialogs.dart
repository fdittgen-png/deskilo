// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The mappings of an accounting connection: what a delivery reads, each key
// of the books named as the target knows it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/accounting_connection_commands.dart';
import '../../domain/accounting_connection.dart';
import '../../domain/accounting_map_choices.dart';
import '../../domain/book_chart.dart';
import '../../providers/accounting_connection_providers.dart';
import '../../providers/accounting_map_choice_providers.dart';
import '../books/book_chart_words.dart';
import 'accounting_targets_sheet.dart';

/// The mappings of [connection], with the doors to add, change and remove
/// one for a billing manager.
Future<void> showMappingsSheet(
  BuildContext context, {
  required String workspaceId,
  required AccountingConnection connection,
  required bool manage,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _MappingsView(
    workspaceId: workspaceId,
    connectionId: connection.id,
    manage: manage,
  ),
);

/// The words of a mapping kind.
String _mapKindLabel(BuildContext context, AccountingMapKind kind) {
  final l10n = context.l10n;
  return switch (kind) {
    AccountingMapKind.account => l10n.acctMapKindAccount,
    AccountingMapKind.tax => l10n.acctMapKindTax,
    AccountingMapKind.party => l10n.acctMapKindParty,
    AccountingMapKind.item => l10n.acctMapKindItem,
  };
}

/// What a choice reads as: a role's label with its qualifier, else the name
/// of the rate, member, site or supplier.
String _choiceText(AppLocalizations l10n, AccountingMapChoice c) {
  final role = c.role;
  if (role == null) return c.name;
  final label = bookRoleLabel(l10n, role);
  final base = c.qualifier == null ? label : '$label · ${c.qualifier}';
  return c.detail.isEmpty ? base : '$base — ${c.detail}';
}

/// What a mapping's local side reads as: the record it stands for, else its
/// key with the role's label.
String _keyText(AppLocalizations l10n, AccountingMap m, AccountingMapChoices choices) {
  final named = choices.named(m.localId);
  if (named != null) return _choiceText(l10n, named);
  if (m.kind == AccountingMapKind.party || m.kind == AccountingMapKind.tax) return m.key;
  final role = m.key.split(':').first;
  final known = BookRole.values.where((r) => r.wire == role).firstOrNull;
  return known == null
      ? m.key
      : '${bookRoleLabel(l10n, known)}${m.key.substring(role.length)}';
}

/// The flag a map carries until it is mapped again.
String? _stateText(AppLocalizations l10n, AccountingMapLocalState s) => switch (s) {
  AccountingMapLocalState.ok || AccountingMapLocalState.unknown => null,
  AccountingMapLocalState.retired => l10n.acctMapStateRetired,
  AccountingMapLocalState.gone => l10n.acctMapStateGone,
  AccountingMapLocalState.unlinked => l10n.acctMapStateUnlinked,
};

class _MappingsView extends ConsumerWidget {
  const _MappingsView({
    required this.workspaceId,
    required this.connectionId,
    required this.manage,
  });

  final String workspaceId;
  final String connectionId;
  final bool manage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final loaded = ref.watch(accountingConnectionsProvider(workspaceId));
    // #4414 kept: the sheet's shell around the shared read failure below
    if (loaded.hasError) {
      return SheetShell(
        title: l10n.acctTargetsTitle,
        children: [
          ReadFailureBanner(
            key: const ValueKey('acct-maps-failed'),
            error: loaded.error!,
            onRetry: () => ref.invalidate(accountingConnectionsProvider(workspaceId)),
          ),
        ],
      );
    }
    final c = loaded.value?.where((x) => x.id == connectionId).firstOrNull;
    if (c == null) return const LoadingView();
    final read = ref.watch(accountingMapChoicesProvider((workspaceId: workspaceId, issuerSiteId: c.issuerSiteId)));
    // read again with every change of the records: the choices stay meanwhile, unless the app is filmed
    final shown = ref.watch(keepsShownPeopleProvider) ? read : read.settledRead;
    final choices = shown.value ??
        const AccountingMapChoices(); // empty-ok: a record not read is named by its key, never offered
    Future<void> edit([AccountingMap? map]) async {
      final saved = await showTask<bool>(
        context,
        size: TaskSize.standard,
        builder: (_) => _MapDialog(
          connectionId: c.id,
          workspaceId: workspaceId,
          issuerSiteId: c.issuerSiteId,
          map: map,
        ),
      );
      if (saved == true) ref.invalidate(accountingConnectionsProvider(workspaceId));
    }

    Future<void> remove(AccountingMap map) async {
      final ok = await runGuarded(
        context,
        domain: 'money',
        message: 'accounting mapping removal failed',
        errorText: l10n.acctConnRefused,
        action: () => ref.read(accountingConnectionCommandProvider).deleteMap(map.id),
      );
      if (ok) ref.invalidate(accountingConnectionsProvider(workspaceId));
    }

    return SheetShell(
      title: l10n.acctMapsTitle(targetLabel(c.targetId)),
      children: [
        Text(l10n.acctMapsIntro, style: Theme.of(context).textTheme.bodySmall),
        if (c.maps.isEmpty)
          Text(l10n.acctMapsEmpty, key: const ValueKey('acct-maps-empty')),
        for (final m in c.maps)
          ListTile(
            key: ValueKey('acct-map-${m.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.acctMapLine(_keyText(l10n, m, choices), m.remote)),
            subtitle: Text(
              [
                if (m.remoteName.isEmpty)
                  _mapKindLabel(context, m.kind)
                else
                  '${_mapKindLabel(context, m.kind)} · ${m.remoteName}',
                ?_stateText(l10n, m.localState),
              ].join('\n'),
              style: m.localState.needsRemap
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
            onTap: manage && c.live ? () => edit(m) : null,
            trailing: manage && c.live
                ? IconButton(
                    key: ValueKey('acct-map-delete-${m.id}'),
                    tooltip: l10n.acctMapDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => remove(m),
                  )
                : null,
          ),
        if (manage && c.live)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('acct-map-add'),
              onPressed: edit,
              icon: const Icon(Icons.add),
              label: Text(l10n.acctMapAdd),
            ),
          ),
      ],
    );
  }
}

class _MapDialog extends ConsumerStatefulWidget {
  const _MapDialog({
    required this.connectionId,
    required this.workspaceId,
    required this.issuerSiteId,
    required this.map,
  });

  final String connectionId;
  final String workspaceId;
  final String issuerSiteId;
  final AccountingMap? map;

  @override
  ConsumerState<_MapDialog> createState() => _MapDialogState();
}

class _MapDialogState extends ConsumerState<_MapDialog> {
  late var _kind = widget.map?.kind ?? AccountingMapKind.account;
  late String? _localId = widget.map == null || widget.map!.localState.needsRemap
      ? null
      : widget.map!.localId;
  late final _fields = FormControllers({
    'code': widget.map?.remoteCode ?? '',
    'id': widget.map?.remoteId ?? '',
    'name': widget.map?.remoteName ?? '',
  });
  MapDraftProblem? _problem;

  /// The record of a map that is in order is fixed; a flagged one is mapped
  /// again by picking a record.
  bool get _recordFixed => widget.map != null && !widget.map!.localState.needsRemap;

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  AccountingMapChoices get _choices =>
      ref
          .read(
            accountingMapChoicesProvider((
              workspaceId: widget.workspaceId,
              issuerSiteId: widget.issuerSiteId,
            )),
          )
          .value ??
      const AccountingMapChoices(); // empty-ok: nothing is offered until the records are read

  AccountingMapDraft get _draft => AccountingMapDraft(
    kind: _kind,
    key: _choices.find(_kind, _localId)?.key ?? '',
    localId: _localId,
    remoteId: _fields['id'].text,
    remoteCode: _fields['code'].text,
    remoteName: _fields['name'].text,
  );

  Future<void> _save() async {
    final problem = mapDraftProblem(_draft);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    final navigator = Navigator.of(context);
    final old = widget.map;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'accounting mapping failed',
      errorText: context.l10n.acctConnRefused,
      action: () async {
        final commands = ref.read(accountingConnectionCommandProvider);
        await commands.saveMap(widget.connectionId, _draft);
        // a map mapped again to another record replaces the flagged one
        if (old != null && old.key != _draft.key) await commands.deleteMap(old.id);
      },
    );
    if (ok && mounted) navigator.pop(true);
  }

  /// The records to pick, under a heading per group; a heading is a choice that cannot be chosen (its value starts
  /// with `#`).
  List<(String, String)> _items(AppLocalizations l10n, AccountingMapChoices choices) {
    final items = <(String, String)>[];
    void group(String? heading, List<AccountingMapChoice> list) {
      if (list.isEmpty) return;
      if (heading != null) items.add(('#$heading', heading));
      for (final c in list) {
        items.add((c.localId, _choiceText(l10n, c)));
      }
    }

    if (_kind == AccountingMapKind.party) {
      group(l10n.acctMapGroupMembers, choices.members);
      group(l10n.featureMultiSite, choices.sites);
      group(l10n.myBusinessSuppliers, choices.suppliers);
    } else {
      group(null, choices.forKind(_kind));
    }
    return items;
  }

  String _recordLabel(AppLocalizations l10n) => switch (_kind) {
    AccountingMapKind.tax => l10n.vatServiceRate,
    AccountingMapKind.party => l10n.acctMapParty,
    _ => l10n.acctMapRole,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(accountingMapChoicesProvider((workspaceId: widget.workspaceId, issuerSiteId: widget.issuerSiteId)));
    // read again with every change of the records: the choices stay meanwhile, unless the app is filmed
    final shown = ref.watch(keepsShownPeopleProvider) ? read : read.settledRead;
    final choices = shown.value ??
        const AccountingMapChoices(); // empty-ok: nothing is offered until the records are read
    final editing = widget.map != null;
    final picked = choices.find(_kind, _localId)?.localId;
    final flag = editing ? _stateText(l10n, widget.map!.localState) : null;
    return TaskChoice(
      title: editing ? _mapKindLabel(context, _kind) : l10n.acctMapAdd,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdownField<AccountingMapKind>(
              key: const ValueKey('acct-map-kind'),
              value: _kind,
              label: l10n.acctMapKind,
              items: [for (final k in AccountingMapKind.values) (k, _mapKindLabel(context, k))],
              onChanged: editing
                  ? null
                  : (k) => setState(() {
                      TaskSession.maybeOf(context)?.markChanged();
                      _kind = k ?? _kind;
                      _localId = null;
                      _problem = null;
                    }),
            ),
            const FormGap(),
            AppDropdownField<String>(
              key: ValueKey('acct-map-record-${_kind.wire}'),
              value: picked,
              label: _recordLabel(l10n),
              helper: flag,
              error: _problem == MapDraftProblem.local ? l10n.acctMapPickMissing : null,
              items: _items(l10n, choices),
              isEnabled: (id) => !id.startsWith('#'),
              onChanged: _recordFixed
                  ? null
                  : (id) => setState(() {
                      TaskSession.maybeOf(context)?.markChanged();
                      _localId = id;
                      _problem = null;
                    }),
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('acct-map-code'),
              controller: _fields['code'],
              label: l10n.acctMapRemoteCode,
              maxLength: TextLimits.accountingRemoteCode,
              error: _problem == MapDraftProblem.remote ? l10n.acctMapRemoteMissing : null,
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('acct-map-id'),
              controller: _fields['id'],
              label: l10n.acctMapRemoteId,
              maxLength: TextLimits.accountingRemoteId,
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('acct-map-name'),
              controller: _fields['name'],
              label: l10n.acctMapRemoteName,
              maxLength: TextLimits.accountingRemoteName,
            ),
          ],
        ),
      actions: [
        TextButton(
          key: const ValueKey('acct-map-cancel'),
          onPressed: () => Navigator.of(context).maybePop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('acct-map-save'),
          onPressed: _save,
          child: Text(MaterialLocalizations.of(context).saveButtonLabel),
        ),
      ],
    );
  }
}
