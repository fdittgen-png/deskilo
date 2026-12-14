// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2582 C2 — one revision of a cost allocation rule: the category, from when,
// why, and a weight per level and office. It is a form, so it opens as a task
// (a sheet on a phone, a side panel at the desk) from the rules list
// (cost_allocation_editor.dart). Saving appends a revision (0531); the server
// checks manageBilling again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_allocation_rule.dart';
import '../../domain/cost_allocation.dart';
import '../../domain/cost_allocation_rules.dart';
import '../../providers/allocation_categories_provider.dart';
import '../../providers/bi_providers.dart';
import '../../providers/workspace_providers.dart';
import 'bi_module_section.dart';

/// The categories a rule may spread, each as the text the purchases filed
/// under it hold and how it reads: the active ones in the business's order,
/// one per text, and [held] (the text the edited rule already names) even
/// when no active category files under it any more.
@visibleForTesting
List<(String, String)> allocationCategoryChoices(
  AppLocalizations l10n,
  List<AllocationCategory> all,
  String? held,
) {
  final out = <(String, String)>[];
  final seen = <String>{};
  for (final c in all) {
    if (c.active && seen.add(c.filed)) out.add((c.filed, c.name(l10n)));
  }
  if (held != null && held.isNotEmpty && seen.add(held)) {
    out.add((held, allocationCategoryName(l10n, all, held)));
  }
  return out;
}

/// How the category a rule names by [filed] reads: the name of the category
/// that files under that text, or the text itself.
String allocationCategoryName(
  AppLocalizations l10n,
  List<AllocationCategory> all,
  String filed,
) {
  for (final c in all) {
    if (c.filed == filed) return c.name(l10n);
  }
  return filed;
}

/// Runs [save]; a refusal is traced and said, never swallowed. True when
/// it was saved.
Future<bool> allocationRuleSaved(BuildContext context, Future<void> Function() save) async {
  final l10n = context.l10n;
  try {
    await save();
    return true;
  } on Object catch (e, st) {
    TraceLogger.instance.error(
      'workspace',
      'save cost allocation rule failed',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) AppSnack.error(context, l10n.allocationRuleSaveFailed);
    return false;
  }
}

/// One revision: the category, from when, why, and a weight per level and
/// office. A weight left empty or 0 names no share.
class CostAllocationRuleForm extends ConsumerStatefulWidget {
  const CostAllocationRuleForm({super.key, required this.workspaceId, required this.rule});

  final String workspaceId;
  final AllocationRule? rule;

  @override
  ConsumerState<CostAllocationRuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends ConsumerState<CostAllocationRuleForm> {
  late String? _category = switch (widget.rule?.category) {
    final held? when held.isNotEmpty => held,
    _ => null,
  };
  late final _basis = TextEditingController(text: widget.rule?.basis ?? '');
  late DateTime _from = widget.rule?.effectiveFrom ?? _monthStart();
  final _weights = <String, TextEditingController>{};
  String? _error;
  bool _saving = false;

  DateTime _monthStart() {
    final now = ref.read(clockProvider).now();
    return DateTime(now.year, now.month);
  }

  TextEditingController _weight(String kind, String id) =>
      _weights.putIfAbsent('$kind:$id', () {
        final known = widget.rule?.weights
            .where((w) => w.resourceKind == kind && w.resourceId == id)
            .firstOrNull;
        return TextEditingController(
          text: known == null ? '' : '${known.weight}',
        );
      });

  @override
  void initState() {
    super.initState();
    // Every weight the revision had, even of a desk or seat not listed
    // below, carries into the next revision.
    for (final w in widget.rule?.weights ?? const <AllocationWeight>[]) {
      _weight(w.resourceKind, w.resourceId);
    }
  }

  @override
  void dispose() {
    _basis.dispose();
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<AllocationWeight> _entered() => [
    for (final MapEntry(:key, :value) in _weights.entries)
      if (int.tryParse(value.text.trim()) case final w? when w > 0)
        AllocationWeight(
          resourceKind: key.split(':').first,
          resourceId: key.substring(key.indexOf(':') + 1),
          weight: w,
        ),
  ];

  Future<void> _submit(AppLocalizations l10n) async {
    final weights = _entered();
    final lineScoped = widget.rule?.purchaseLineId != null;
    final String? error;
    if (!lineScoped && _category == null) {
      error = l10n.allocationRuleNeedsCategory;
    } else if (_basis.text.trim().isEmpty) {
      error = l10n.allocationRuleNeedsBasis;
    } else if (weights.isEmpty) {
      error = l10n.allocationRuleNeedsWeight;
    } else {
      error = null;
    }
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _saving = true);
    final save = ref.read(saveAllocationRuleProvider);
    final saved = await allocationRuleSaved(
      context,
      () => save(
        widget.workspaceId,
        widget.rule,
        AllocationRuleDraft(
          category: lineScoped ? '' : _category!,
          purchaseLineId: widget.rule?.purchaseLineId,
          effectiveFrom: _from,
          basis: _basis.text.trim(),
          weights: weights,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final material = MaterialLocalizations.of(context);
    // Watched, so the command lives until the save it runs has finished.
    ref.watch(saveAllocationRuleProvider);
    final currency = ref.watch(currentWorkspaceProvider).value?.currencyCode;
    final preview = allocateByLargestRemainder(10000, _entered());
    return TaskChoice(
      title: widget.rule == null ? l10n.allocationRuleNew : l10n.allocationRuleEdit,
      content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.rule?.purchaseLineId == null)
                AsyncReadBody<List<AllocationCategory>>.part(
                  value: ref.watch(
                    allocationCategoriesProvider(widget.workspaceId),
                  ),
                  onRetry: () => ref.invalidate(
                    allocationCategoriesProvider(widget.workspaceId),
                  ),
                  data: (all) => AppDropdownField<String>(
                    key: const ValueKey('allocation-category'),
                    label: l10n.allocationRuleCategory,
                    value: _category,
                    items: allocationCategoryChoices(
                      l10n,
                      all,
                      widget.rule?.category,
                    ),
                    // the field shows the pick; the form reads it on save
                    onChanged: (v) => _category = v,
                  ),
                )
              else
                Text(l10n.allocationRuleOneLine),
              AppTextField(
                key: const ValueKey('allocation-basis'),
                controller: _basis,
                maxLength: TextLimits.allocationRuleBasis,
                label: l10n.allocationRuleBasis,
              ),
              ListTile(
                key: const ValueKey('allocation-from'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.allocationRuleFrom),
                subtitle: Text(appFormatOf(context).dates(DateShape.numeric).format(_from)),
                trailing: const Icon(Icons.event),
                onTap: () async {
                  final day = await showAppDatePicker(
                    context: context,
                    initialDate: _from,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(_from.year + 5),
                  );
                  if (day != null) setState(() => _from = day);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.allocationRuleWeights,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final (kind, id, name) in allocationResourcesOf(ref))
                Padding(
                  padding: kind == allocationKindOffice
                      ? const EdgeInsetsDirectional.only(start: AppSpacing.lg)
                      : EdgeInsetsDirectional.zero,
                  child: AppTextField(
                    key: ValueKey('allocation-weight-$kind-$id'),
                    label: name,
                    controller: _weight(kind, id),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              if (preview != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    l10n.allocationRulePreview(
                      biMoneyCell(10000, locale, currency),
                      [
                        for (final s in preview)
                          biMoneyCell(s.minor, locale, currency),
                      ].join(' / '),
                    ),
                    key: const ValueKey('allocation-preview'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (_error case final error?)
                Text(
                  error,
                  key: const ValueKey('allocation-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
      actions: [
        TextButton(
          key: const ValueKey('allocation-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('allocation-save'),
          onPressed: _saving ? null : () => _submit(l10n),
          child: Text(material.saveButtonLabel),
        ),
      ],
    );
  }
}
