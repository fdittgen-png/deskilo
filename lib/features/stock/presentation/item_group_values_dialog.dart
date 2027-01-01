// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an item takes from its group that its form has no field for: the tag, the label format, the VAT it is bought
// under, its units with factor and price, and what only the group sets. Each says where the value in force comes from
// ("From Drinks since 3 Dec", or "Own value" with a way back to the group's). A value the form changes stands here only
// for the date from which the group gives it. The group itself is changed in the form. Each change is one save of its
// own, at the revision read just before.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_reads.dart';
import '../domain/item_groups.dart';
import '../domain/stock_service_creator.dart';
import '../providers/stock_providers.dart';
import '../providers/workspace_units_providers.dart';
import 'item_group_text.dart';
import 'item_group_unit_rows.dart';
import 'label_format_field.dart';
import 'stock_config_text.dart';

/// Opens the settings the item [itemId] takes from its group and its form does not hold.
Future<void> showItemGroupValues(BuildContext context, {required String workspaceId, required String itemId, required String itemName}) =>
    showAppDialog<void>(
      context: context,
      builder: (_) => _ValuesDialog(workspaceId: workspaceId, itemId: itemId, itemName: itemName),
    );

typedef _Loaded = ({List<ItemGroup> groups, ItemEffective effective, int revision});

/// What the dialog shows now: what was read, and a line to say.
typedef _View = ({Future<_Loaded> read, String? problem});

/// The settings the form of an item changes: they stand here only with the date of the group.
final _inForm = {ItemGroupParam.tracking.wire, ItemGroupParam.shelfLifeDays.wire, ItemGroupParam.inventoryUnit.wire, 'vat_rate_id'};

/// The dialog of one item; what it shows is held in a notifier and replaced as things happen.
class _ValuesDialog extends ConsumerStatefulWidget {
  const _ValuesDialog({required this.workspaceId, required this.itemId, required this.itemName});

  final String workspaceId;
  final String itemId;
  final String itemName;

  @override
  ConsumerState<_ValuesDialog> createState() => _ValuesDialogState();
}

class _ValuesDialogState extends ConsumerState<_ValuesDialog> {
  late final ValueNotifier<_View> _view = ValueNotifier((read: _load(), problem: null));

  /// The business's VAT rates an item may take its own of (none for someone who may not change what an item costs,
  /// and none in a business that is not registered for VAT).
  List<StockVatChoice> _vatChoices = const [];

  @override
  void initState() {
    super.initState();
    if (_mayChangeUnits) unawaited(_readVat());
  }

  /// Reads the rates the item may take one of its own from.
  Future<void> _readVat() async {
    final read = await offeredVatChoices(ref.read(stockServiceCreatorProvider), widget.workspaceId);
    if (mounted) setState(() => _vatChoices = read);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  Future<_Loaded> _load() =>
      StockReads(ref.read(stockConfigCommandsProvider), groups: ref.read(itemGroupsProvider)).groupOf(widget.workspaceId, widget.itemId);

  void _reload({String? say}) {
    if (mounted) _view.value = (read: _load(), problem: say);
  }

  /// Says [problem] under what is shown.
  void _say(String problem) => _view.value = (read: _view.value.read, problem: problem);

  /// Gives the item its own value for [parameter], whatever its group says; the server refuses what cannot hold (a tag
  /// per piece needs tracking by piece) and the refusal is said here.
  Future<void> _setOwn(int revision, String parameter, Object value) async {
    final l10n = context.l10n;
    final problem = await guardSave(
      domain: 'stock',
      message: 'an item was not given its own value',
      action: () async {
        await ref.read(itemGroupsProvider).setOverride(widget.workspaceId, newRequestId(), (itemId: widget.itemId, expectedRevision: revision, parameter: parameter, mode: 'set', value: value));
        _reload();
      },
      problem: (e) => stockProblemText(l10n, e, subject: StockSubject.group),
    );
    // the field shows the value in force: read it again, so a refused choice does not stay on the screen
    if (problem != null && mounted) _reload(say: problem);
  }

  /// #4479 -- gives the item its own unit: each parameter of the block that was filled is set, one after the other, each at the
  /// revision the one before left.
  Future<void> _setOwnUnit(ItemUnitBlock block, ItemEffective effective, _Loaded data) async {
    final l10n = context.l10n;
    final units = await ref.read(workspaceUnitListProvider(widget.workspaceId).future);
    if (!mounted) return;
    final form = ownUnitForm(block: block, effective: effective, format: appFormatOf(context), workspaceId: widget.workspaceId, units: units);
    final saved = await showAppFormSheet(
      context,
      AppFormSheet(
        title: itemUnitBlockLabel(l10n, block),
        submitLabel: l10n.itemGroupSetOwn,
        submitKey: const ValueKey('item-group-unit-own-save'),
        validate: () => form.fields.errors(l10n),
        onSubmit: () => _sendUnits({for (final e in form.values().entries) if (e.value != null) e.key: e.value!}, own: true),
        builder: (context, refresh) => form.widgets(l10n, (f) {
          f();
          refresh();
        }, () {}),
      ),
    );
    if (saved && mounted) _reload();
  }

  Future<void> _useGroupUnits(ItemUnitBlock block, ItemEffective effective) async {
    final problem = await _sendUnits({for (final p in block.parameters) if (effective.params[p]?.own ?? false) p: ''}, own: false);
    if (!mounted) return;
    problem == null ? _reload() : _say(problem);
  }

  /// One override call per parameter, each at the revision the last one left (a save raises it by one); null when all were made.
  Future<String?> _sendUnits(Map<String, Object> values, {required bool own}) async {
    final l10n = context.l10n;
    final port = ref.read(itemGroupsProvider);
    return guardSave(
      domain: 'stock',
      message: 'an item unit was not saved against its group',
      action: () async {
        for (final e in values.entries) {
          final revision = (await _load()).revision;
          await port.setOverride(widget.workspaceId, newRequestId(), (itemId: widget.itemId, expectedRevision: revision, parameter: e.key, mode: own ? 'set' : 'inherit', value: own ? e.value : null));
        }
      },
      problem: (e) => stockProblemText(l10n, e, subject: StockSubject.group),
    );
  }

  Future<void> _useGroup(int revision, String parameter) async {
    final l10n = context.l10n;
    final problem = await guardSave(
      domain: 'stock',
      message: 'an item was not given back to its group',
      action: () async {
        await ref.read(itemGroupsProvider).setOverride(widget.workspaceId, newRequestId(), (itemId: widget.itemId, expectedRevision: revision, parameter: parameter, mode: 'inherit', value: null));
        _reload();
      },
      problem: (e) => stockProblemText(l10n, e, subject: StockSubject.group),
    );
    if (problem != null && mounted) _say(problem);
  }

  /// #4523 -- whether the business prints labels (stockLabels): only then the item's label format is chosen here.
  bool get _labelsOn => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockLabels);

  /// #4523 -- the text the item's label format held before the upgrade cleared it; read once, null when there is none
  /// or it cannot be read (the picker still works).
  late final Future<String?> _labelLost = _labelsOn
      ? guardRead(
          domain: 'stock',
          message: 'the label of an item could not be read',
          read: () async => (await ref.read(stockLabelsProvider).items(widget.workspaceId, [widget.itemId])).firstOrNull?.formatLost,
          fallback: (_) => null,
        )
      : Future.value();

  /// The units are what an item costs or sells for: changed only by someone who may manage services AND see the finances.
  bool get _mayChangeUnits {
    final held = ref.read(myPermissionsProvider);
    return held.contains(WorkspacePermission.manageServices) && held.contains(WorkspacePermission.viewFinances);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('item-group-values'),
      title: Text(l10n.itemGroupValuesTitle(widget.itemName)),
      content: SizedBox(
        width: 460,
        child: ValueListenableBuilder<_View>(
          valueListenable: _view,
          builder: (context, view, _) => FutureBuilder<_Loaded>(
            future: view.read,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(l10n.itemGroupFailed, key: const ValueKey('item-group-values-failed'));
              final data = snapshot.data;
              if (data == null) return const LoadingView();
              return SingleChildScrollView(child: _body(context, l10n, view, data));
            },
          ),
        ),
      ),
      actions: [TextButton(key: const ValueKey('item-group-values-close'), onPressed: () => Navigator.of(context).pop(), child: Text(l10n.itemGroupClose))],
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n, _View view, _Loaded data) {
    final current = data.effective.groupId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.labelWithValue(l10n.taxRefGroup, data.groups.where((g) => g.id == current).firstOrNull?.name ?? l10n.itemGroupAssignNone),
          key: const ValueKey('item-group-values-group'),
        ),
        const Divider(),
        for (final p in itemGroupEditable)
          if (data.effective.params[p] case final param? when _shows(p, param)) _param(context, l10n, p, param, canGiveBack: current != null, revision: data.revision),
        // #4479 -- the units follow the group live: from it, or the item's own
        if (current != null)
          for (final block in ItemUnitBlock.values)
            ItemGroupUnitRow(
              block: block,
              effective: data.effective,
              canChange: _mayChangeUnits,
              onSetOwn: () => unawaited(_setOwnUnit(block, data.effective, data)),
              onUseGroup: () => unawaited(_useGroupUnits(block, data.effective)),
            ),
        if (view.problem != null) Text(view.problem!, key: const ValueKey('item-group-values-problem')),
      ],
    );
  }

  /// Whether [param], the value in force for [p], has something to say here.
  bool _shows(String p, EffectiveParam param) => switch (p) {
    _ when _inForm.contains(p) => param.since != null && !param.own,
    groupParamTillShowsStock => _stockOnKeys,
    _ => true,
  };

  /// #4520 -- the stock on the till keys is asked for (counterStockOnKeys): only then is the item's setting offered.
  bool get _stockOnKeys => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterStockOnKeys);

  Widget _param(BuildContext context, AppLocalizations l10n, String p, EffectiveParam param, {required bool canGiveBack, required int revision}) => Padding(
    key: ValueKey('item-group-param-$p'),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.labelWithValue(itemGroupParamLabel(l10n, p), itemGroupValueText(l10n, appFormatOf(context), p, param.value))),
        Text(_source(context, l10n, param), key: ValueKey('item-group-source-$p'), style: Theme.of(context).textTheme.bodySmall),
        if (ItemGroupParam.of(p) == ItemGroupParam.tagMode)
          Row(
            children: [
              Expanded(
                child: AppDropdownField<String?>(
                  key: const ValueKey('item-group-tag-mode'),
                  label: l10n.itemGroupTagModeOwn,
                  value: param.value as String?,
                  items: [for (final m in const ['none', 'per_batch', 'per_unit']) (m, itemGroupValueText(l10n, appFormatOf(context), 'tag_mode', m))],
                  onChanged: (v) {
                    if (v != null && v != param.value) unawaited(_setOwn(revision, p, v));
                  },
                ),
              ),
              HelpDot(l10n.itemGroupTagModeOwn, anchor: MoneyHelpAnchor.moneyStockRfid),
            ],
          ),
        if (p == groupParamPurchaseVat && _vatChoices.isNotEmpty) _ownVat(l10n, p, param, revision),
        // #4523 -- the item's own label format, offered where the business prints labels
        if (p == groupParamLabelTemplate && _labelsOn)
          FutureBuilder<String?>(
            future: _labelLost,
            builder: (context, lost) => LabelFormatField(
              fieldKey: const ValueKey('item-group-label-format'),
              label: l10n.printLabelsItemFormat,
              value: param.value as String?,
              lost: param.value == null ? lost.data : null,
              allowNone: false,
              onChanged: (v) {
                if (v != null && v != param.value) unawaited(_setOwn(revision, p, v));
              },
            ),
          ),
        if (param.own && canGiveBack)
          TextButton(key: ValueKey('item-group-use-$p'), onPressed: () => _useGroup(revision, p), child: Text(l10n.itemGroupUseGroup)),
      ],
    ),
  );

  /// #4479 -- an item takes its own VAT rate of the business's rates; its group's stays when it picks none.
  Widget _ownVat(AppLocalizations l10n, String p, EffectiveParam param, int revision) => AppDropdownField<String?>(
    key: ValueKey('item-group-own-$p'),
    label: l10n.itemGroupSetOwn,
    value: param.own ? param.value as String? : null,
    items: [(null, l10n.itemGroupNotSet), for (final v in _vatChoices) (v.id, v.label)],
    onChanged: (v) {
      if (v != null && v != param.value) unawaited(_setOwn(revision, p, v));
    },
  );

  String _source(BuildContext context, AppLocalizations l10n, EffectiveParam p) {
    if (p.own) return l10n.itemGroupOwn;
    final group = p.group;
    if (group == null) return '';
    final since = p.since;
    return since == null ? l10n.itemGroupFrom(group) : l10n.itemGroupFromSince(group, appFormatOf(context).date(since));
  }
}
