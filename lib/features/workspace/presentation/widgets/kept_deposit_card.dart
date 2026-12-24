// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- how a paid appointment deposit is treated when the person cancels after the free cancellation or does not
// come (sessions.kept_deposit_treatment): kept as invoiced, credited with a cancellation indemnity outside the scope of
// VAT, or returned. The treatment the business's country suggests (its tax reference) is preselected, and the owner
// confirms it after checking with their accountant; until then the server returns every kept deposit. The choice is
// stored as a setting, whose history keeps who chose and when. Shown among the business's settings, after those of the
// appointments ([KeptDeposits]), while the appointments are on and a deposit is asked, to whoever may change them.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/settings.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/service_deposits_provider.dart';
import '../../providers/settings_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setting_value_text.dart';

/// The setting's key and the treatments it may hold ('' : not chosen yet).
const keptDepositSettingKey = 'sessions.kept_deposit_treatment';
const _key = keptDepositSettingKey;

/// The setting with the deposit's share of the price the business asks for every appointment.
const _percentKey = 'sessions.appointment_deposit_percent';
const _treatments = ['kept_invoiced', 'indemnity', 'returned'];

/// The card among the settings: shown while the appointments are on and a deposit is asked, by the business or by one of
/// its services, to whoever may change the business's settings, with the treatment the business's country suggests (its tax reference; returned where it names none or is not read).
class KeptDeposits extends ConsumerWidget {
  const KeptDeposits({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null ||
        !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments) ||
        !ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings)) {
      return const SizedBox.shrink();
    }
    final percent = ref.watch(settingsSetProvider(workspace.id)).value?.read<int>(_percentKey) ?? 0;
    // services that could not be read may ask one: the choice is shown rather than kept from the owner
    final ofService = ref.watch(serviceDepositsProvider);
    if (percent <= 0 && !(ofService.settled ?? !ofService.isLoading)) return const SizedBox.shrink();
    final country = workspace.countryCode;
    final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: KeptDepositCard(
        workspaceId: workspace.id,
        suggested: reference == null ? 'returned' : reference.keptDepositSuggestion(country),
      ),
    );
  }
}

/// The choice of how a kept deposit is treated.
class KeptDepositCard extends ConsumerStatefulWidget {
  const KeptDepositCard({required this.workspaceId, required this.suggested, super.key});

  final String workspaceId;

  /// The treatment the business's country suggests (`kept_invoiced`, `indemnity` or `returned`), preselected until the
  /// owner has chosen.
  final String suggested;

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
    final suggested = widget.suggested;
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
            HelpRow(
              title: l10n.keptDepositTitle,
              topic: l10n.keptDepositTitle,
              anchor: HelpAnchor.sessionAppointments,
              contentPadding: EdgeInsets.zero,
            ),
            ConstrainedBox(
              // content-fit: a paragraph, readable on a wide page.
              constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
              child: Text(l10n.keptDepositBody),
            ),
            AppChoiceChips<String>(
              key: const ValueKey('kept-deposit-treatment'),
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
