// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups in the settings of the community: all of them with for whom they are, and which one older versions of the app show.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/whatsapp_group_commands.dart';
import '../../domain/whatsapp_group.dart';
import '../../domain/whatsapp_group_refusal.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'whatsapp_audience_words.dart';
import 'whatsapp_group_actions.dart';
import 'whatsapp_group_dialogs.dart';
import 'whatsapp_group_form.dart';
import 'whatsapp_group_qr.dart';

/// The list of the groups of a business for those who manage them. [help] stands beside the heading; [onChanged] is told after each
/// change, because the row of the business follows the group older versions of the app show.
class WhatsappGroupsSettings extends ConsumerStatefulWidget {
  const WhatsappGroupsSettings({super.key, required this.workspaceId, this.help, this.onChanged});

  final String workspaceId;
  final Widget? help;
  final VoidCallback? onChanged;

  @override
  ConsumerState<WhatsappGroupsSettings> createState() => _WhatsappGroupsSettingsState();
}

class _WhatsappGroupsSettingsState extends ConsumerState<WhatsappGroupsSettings> {
  bool _busy = false;

  WhatsappGroupCommands get _commands => ref.read(whatsappGroupCommandsProvider);

  /// Reads the groups again, here and wherever they are shown, and tells the page.
  void _changed() {
    unawaited(savedTo(ref, const [whatsappGroupsTable]));
    widget.onChanged?.call();
  }

  /// Runs one change of the list; a refusal is told in words and the list read again.
  Future<void> _run(String message, Future<void> Function() action) async {
    final l10n = context.l10n;
    WhatsappGroupProblem? refused;
    setState(() => _busy = true);
    await runGuarded(
      context,
      domain: 'members',
      message: message,
      errorText: l10n.whatsappGroupFailed,
      action: () async {
        try {
          await action();
        } on WhatsappGroupRefused catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'members', message, error: e.problem.name, stackTrace: st);
          refused = e.problem;
        }
      },
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (refused case final problem?) AppSnack.error(context, whatsappProblemText(l10n, problem));
    _changed();
  }

  /// Opens the form of [group] or of a new one. When a group for everybody became one for some, the advice about its link follows.
  Future<void> _open([ManagedWhatsappGroup? group]) async {
    final saved = await showWhatsappGroupForm(context, workspaceId: widget.workspaceId, group: group);
    if (!mounted) return;
    _changed();
    if (saved == null || !saved.becameRestricted) return;
    await showWhatsappLinkAdvice(context);
  }

  /// Asks first, says what goes with it, and deletes [group].
  Future<void> _delete(ManagedWhatsappGroup group) async {
    final sure = await askWhatsappGroupDeletion(context, group.name);
    if (!sure || !mounted) return;
    await _run('WhatsApp group not deleted', () => _commands.delete(widget.workspaceId, group.id));
  }

  /// Puts the group at [from] one place up or down.
  Future<void> _move(List<ManagedWhatsappGroup> groups, int from, int by) {
    final ids = [for (final group in groups) group.id];
    ids.insert(from + by, ids.removeAt(from));
    return _run('WhatsApp groups not ordered', () => _commands.arrange(widget.workspaceId, ids));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final provider = managedWhatsappGroupsProvider(widget.workspaceId);
    final read = ref.watch(provider);
    return Column(
      key: const ValueKey('whatsapp-groups-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [Expanded(child: Text(l10n.whatsappGroupsTitle, style: text.titleMedium)), ?widget.help]),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.whatsappGroupsIntro, style: text.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        ...switch (read) {
          AsyncValue(value: final groups?) => _list(groups),
          // #4414 kept: a refusal is no failed read, and asking again would not change it
          AsyncError(error: WhatsappGroupRefused(:final problem)) => [Text(whatsappProblemText(l10n, problem))],
          AsyncError(:final error) => [
            ReadFailureBanner(
              error: error,
              retryKey: const ValueKey('whatsapp-groups-settings-again'),
              onRetry: () => ref.invalidate(provider),
            ),
          ],
          _ => const [LoadingView()],
        },
      ],
    );
  }

  /// The groups, the way to add one, how one finds a link, and the choice for older versions of the app.
  List<Widget> _list(List<ManagedWhatsappGroup> groups) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    final choices = ref.watch(whatsappAudienceChoicesProvider(whatsappChoicesOf(context, widget.workspaceId))).value;
    return [
      if (groups.isEmpty) Text(l10n.whatsappGroupsNone),
      for (final (at, group) in groups.indexed)
        _GroupRow(
          group: group,
          choices: choices,
          onOpen: _busy ? null : () => _open(group),
          entries: [
            PageMoreEntry(
              key: ValueKey('whatsapp-group-qr-${group.id}'),
              label: l10n.whatsappGroupQr,
              onSelected: () => showWhatsappGroupQr(context, workspaceId: widget.workspaceId, group: group),
            ),
            if (at > 0)
              PageMoreEntry(key: ValueKey('whatsapp-group-up-${group.id}'), label: l10n.expenseCategoryMoveUp, onSelected: () => _move(groups, at, -1)),
            if (at < groups.length - 1)
              PageMoreEntry(key: ValueKey('whatsapp-group-down-${group.id}'), label: l10n.expenseCategoryMoveDown, onSelected: () => _move(groups, at, 1)),
            PageMoreEntry(key: ValueKey('whatsapp-group-delete-${group.id}'), label: l10n.commonDelete, onSelected: () => _delete(group)),
          ],
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('whatsapp-group-add'),
          onPressed: _busy ? null : _open,
          icon: const Icon(Icons.add),
          label: Text(l10n.whatsappGroupAdd),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text([l10n.whatsappGroupHowFind, l10n.whatsappGroupHowCopy, l10n.whatsappGroupHowReset].join(' '), style: small),
      if (groups.isNotEmpty)
        _OlderApps(
          groups: groups,
          onChosen: _busy
              ? null
              : (id) => unawaited(
                  _run('WhatsApp group of older apps not chosen', () => _commands.chooseForOlderApps(widget.workspaceId, id)),
                ),
        ),
    ];
  }
}

/// Older versions of the app show the chosen group only while it is in use and for everybody.
bool _olderShow(ManagedWhatsappGroup group) => group.olderApps && group.inUse && group.audience.kind == WhatsappAudienceKind.everybody;

/// One group in the list: its name, for whom it is, and what is to be known of it; a tap changes it.
class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, required this.choices, required this.onOpen, required this.entries});

  final ManagedWhatsappGroup group;
  final WhatsappAudienceChoices? choices;

  /// Null while a change of the list runs.
  final VoidCallback? onOpen;
  final List<PageMoreEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('whatsapp-group-row-${group.id}'), // recorder-key: one for each group
      contentPadding: EdgeInsets.zero,
      enabled: onOpen != null,
      leading: Icon(group.inUse ? Icons.groups_outlined : Icons.block),
      title: Text(group.name),
      subtitle: Text(
        [
          whatsappAudienceLine(l10n, group.audience, choices),
          if (!group.inUse) l10n.whatsappGroupOff,
          if (_olderShow(group)) l10n.whatsappGroupOlderMark,
          if (!group.linkOk) l10n.whatsappGroupLinkIncomplete,
          if (group.reports > 0) l10n.whatsappGroupReports(group.reports),
        ].join('\n'),
      ),
      onTap: onOpen,
      trailing: PageMoreMenu(enabled: onOpen != null, entries: entries),
    );
  }
}

/// Which group older versions of the app show: one of those for everybody, or none.
class _OlderApps extends StatelessWidget {
  const _OlderApps({required this.groups, required this.onChosen});

  final List<ManagedWhatsappGroup> groups;

  /// Told the id of the group, null for none; null while a change of the list runs.
  final ValueChanged<String?>? onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chosen = groups.where((group) => group.olderApps).firstOrNull?.id ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        AppDropdownField<String>(
          key: const ValueKey('whatsapp-older-apps'),
          label: l10n.whatsappOlderTitle,
          value: chosen,
          items: [
            ('', l10n.whatsappOlderNone),
            for (final group in groups)
              if (group.audience.kind == WhatsappAudienceKind.everybody || group.olderApps) (group.id, group.name),
          ],
          onChanged: onChosen == null
              ? null
              : (id) {
                  if (id != null && id != chosen) onChosen!(id.isEmpty ? null : id);
                },
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.whatsappOlderHelp, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
