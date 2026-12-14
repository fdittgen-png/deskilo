// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- how a paid appointment deposit is treated when the person cancels after the free cancellation or does not
// come (sessions.kept_deposit_treatment): kept as invoiced, credited with a cancellation indemnity outside the scope of
// VAT, or returned. The treatment the business's country suggests (its tax reference) is preselected, and the owner
// confirms it after checking with their accountant; until then the server returns every kept deposit. The choice is
// stored as a setting, whose history keeps who chose and when.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../workspace/presentation/setting_value_text.dart';
import '../../../workspace/providers/settings_providers.dart';
import '../../providers/bank_statement_providers.dart' show currentWorkspaceProvider, readyWorkspaceContextProvider;

/// The setting's key and the treatments it may hold ('' : not chosen yet).
const _key = 'sessions.kept_deposit_treatment';
const _treatments = ['kept_invoiced', 'indemnity', 'returned'];

/// The choice of how a kept deposit is treated, for whoever may change the business's settings.
class KeptDepositCard extends ConsumerStatefulWidget {
  const KeptDepositCard({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  ConsumerState<KeptDepositCard> createState() => _KeptDepositCardState();
}

class _KeptDepositCardState extends ConsumerState<KeptDepositCard> {
  /// The treatment picked here and not saved yet; null: what is stored, else the suggestion.
  String? _picked;
  bool _busy = false;

  Future<void> _save(SettingDefinition definition, String value) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    final ok = await runGuarded(
      context,
      domain: 'sessions',
      message: 'kept deposit treatment failed',
      errorText: l10n.keptDepositFailed,
      action: () => ref.read(settingsCommandsProvider).save(
        workspaceId: widget.workspaceId,
        definition: definition,
        text: value,
        note: l10n.keptDepositNote,
      ),
    );
    ref
      ..invalidate(settingsSetProvider(widget.workspaceId))
      ..invalidate(currentSettingsProvider);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _picked = null;
    });
    if (ok) AppSnack.success(context, l10n.workspaceSettingsSaved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = ref.watch(settingsSetProvider(widget.workspaceId)).value;
    final definition = settings?.definitions[_key];
    if (settings == null || definition == null) return const SizedBox.shrink();
    final stored = settings.read<String>(_key);
    final country = ref.watch(currentWorkspaceProvider).value?.countryCode;
    final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
    final suggested = country == null || reference == null ? 'returned' : reference.keptDepositSuggestion(country);
    final shown = _picked ?? (stored.isEmpty ? suggested : stored);
    final editable = definition.editable && !settings.holdsDefaultsOnly && !_busy;
    return Card(
      key: const ValueKey('kept-deposit-card'),
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            HelpDotTitle(
              l10n.keptDepositTitle,
              l10n.keptDepositTitle,
              anchor: HelpAnchor.sessionAppointments,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(l10n.keptDepositBody),
            AppChoiceChips<String>(
              choices: [
                for (final t in _treatments)
                  AppChoice(
                    value: t,
                    key: ValueKey('kept-deposit-$t'),
                    label: t == suggested ? l10n.keptDepositSuggested(settingChoiceLabel(l10n, _key, t))
                        : settingChoiceLabel(l10n, _key, t),
                    enabled: editable,
                  ),
              ],
              selected: shown,
              onSelected: (t) => setState(() => _picked = t),
            ),
            InlineBanner(
              icon: Icons.info_outline,
              severity: InlineBannerSeverity.info,
              text: l10n.keptDepositAccountant,
            ),
            Text(
              key: const ValueKey('kept-deposit-status'),
              stored.isEmpty ? l10n.keptDepositNotChosen : l10n.keptDepositChosen(settingChoiceLabel(l10n, _key, stored)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (stored != shown)
              FilledButton(
                key: const ValueKey('kept-deposit-confirm'),
                onPressed: editable ? () => _save(definition, shown) : null,
                child: Text(l10n.keptDepositConfirm),
              ),
          ],
        ),
      ),
    );
  }
}
