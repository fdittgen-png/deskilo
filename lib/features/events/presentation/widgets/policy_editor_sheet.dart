// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor behind one validation rule. It lived inside
// validation_settings_screen.dart until #840 added the chained-validation
// switches and pushed that file past its budget; the screen keeps the
// list and the summaries, this file keeps the form.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/amount_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/validation_policy.dart';
import '../../domain/validator_scope.dart';
import '../../domain/workspace_event.dart';
import 'policy_kept_choices.dart';
import 'validation_scope_picker.dart';

/// One pickable validator: the id the policy stores, and the name shown.
typedef AdminChoice = ({String id, String name});

/// Edits one policy row. Pops the edited [ValidationPolicy] on save, null
/// on cancel. Save is blocked (with a message) when the required count can
/// never be reached by the eligible pool — owners + eligible admins, plus
/// one for the subject's own accept on admin-initiated events.
class PolicyEditorSheet extends StatefulWidget {
  const PolicyEditorSheet({
    super.key,
    required this.title,
    required this.initial,
    required this.admins,
    required this.people,
    required this.ownerCount,
    required this.currency,
    required this.scopesOn,
    required this.chainOn,
  });

  final String title;
  final ValidationPolicy initial;
  final List<AdminChoice> admins;

  /// #732 — every active non-owner, for the LISTED scope.
  final List<AdminChoice> people;
  final int ownerCount;

  /// The currency of the business, which the amount of a rule is in.
  final String currency;
  final bool scopesOn;

  /// #840 — the owner exception and one-at-a-time asking.
  final bool chainOn;

  @override
  State<PolicyEditorSheet> createState() => PolicyEditorSheetState();
}

class PolicyEditorSheetState extends State<PolicyEditorSheet> {
  static const _maxRequired = 10;

  /// The domains where an amount exists to compare with.
  bool get _amountDomain => const {
        'payment', 'expense', 'service_charge', 'invoice_issue', 'invoice_void',
        'refund', 'invoice_payment', 'invoice_writeoff',
      }.contains(widget.initial.eventType);

  late int _requiredCount = widget.initial.requiredCount.clamp(1, _maxRequired);

  /// The format the amount is written and read in.
  late final String _amountLocale = appFormatOf(context).locale;

  /// The stored amount as the field first shows it; empty when the rule
  /// holds for every amount.
  late final String _shownAmount = widget.initial.minAmountCents == 0
      ? ''
      : amountInputText(widget.initial.minAmountCents,
          currency: widget.currency, locale: _amountLocale);
  TextEditingController? _amountText;

  /// The text of the amount, made when it is first read: a rule whose amount
  /// is not shown is left without it.
  TextEditingController get _minAmount =>
      _amountText ??= TextEditingController(text: _shownAmount);
  final GlobalKey _amountPlace = GlobalKey();
  bool _amountRefused = false;
  late bool _adminsMayValidate = widget.initial.adminsMayValidate;
  late bool _ownerRequired = widget.initial.ownerRequired;

  /// Who validates, as the rule stores it: the stored choice keeps applying
  /// while the choice of it is switched off.
  late ValidatorScope _scope =
      ValidatorScope.fromWire(widget.initial.validatorScope);

  /// Whether who validates is saved as it was stored: a scope this version
  /// does not know, or one the editor cannot offer while the choice is off.
  bool get _keepsScope =>
      _scope == ValidatorScope.unknown ||
      (!widget.scopesOn && _scope != ValidatorScope.admins);
  late final Set<String> _selectedPeople = {
    for (final id in widget.initial.eligibleAdminIds)
      if (widget.people.any((a) => a.id == id)) id,
  };

  /// #629 — only the reservation_delete row offers these.
  late bool _autoValidateAdmin = widget.initial.autoValidateAdmin;
  late bool _autoValidateOwner = widget.initial.autoValidateOwner;

  /// The owner's exception and the order, as stored; without the function
  /// they are shown as text and saved as they were.
  late bool _ownerMaySelfValidate = widget.initial.ownerMaySelfValidate;
  late bool _sequential = widget.initial.sequential;

  /// The DELIBERATE exception to "nobody validates their own event"
  /// (0086) is scoped to booking deletions; every other card hides it.
  bool get _offersAutoValidation =>
      widget.initial.eventType == EventType.reservationDelete.dbName;

  /// Empty = all admins. Stored ids of members no longer pickable are
  /// dropped so the pool math below never counts ghosts.
  late final Set<String> _selectedAdminIds = {
    for (final id in widget.initial.eligibleAdminIds)
      if (widget.admins.any((a) => a.id == id)) id,
  };

  bool _notEnough = false;

  /// Distinct members who could contribute an accept under the current
  /// switches (mirrors respond_to_event eligibility, migration 0017).
  int get _poolSize =>
      widget.ownerCount +
      switch (_scope) {
        ValidatorScope.members => widget.people.length,
        ValidatorScope.listed => _selectedPeople.length,
        _ => !_adminsMayValidate
            ? 0
            : _selectedAdminIds.isEmpty
                ? widget.admins.length
                : _selectedAdminIds.length,
      };

  /// The amount of the rule as entered, in the currency's smallest unit;
  /// null when the text is no amount. Untouched, or not shown at all, it
  /// is the stored number.
  int? get _amount {
    if (_minAmount.text == _shownAmount) return widget.initial.minAmountCents;
    final read = readAmountInput(_minAmount.text,
        locale: _amountLocale, currency: widget.currency, allowNegative: false);
    return read.problem == null ? read.minor ?? 0 : null;
  }

  @override
  void dispose() {
    _amountText?.dispose();
    super.dispose();
  }

  void _save() {
    final amount = _amount;
    // +1: on admin-initiated events the subject's accept counts too.
    final notEnough = _requiredCount > _poolSize + 1;
    if (amount == null || notEnough) {
      setState(() {
        _amountRefused = amount == null;
        _notEnough = notEnough;
      });
      // the reason stands under the field, which a long rule scrolls away
      if (amount == null) {
        if (_amountPlace.currentContext case final place?) {
          unawaited(Scrollable.ensureVisible(place, alignment: 0.5));
        }
      }
      return;
    }
    Navigator.of(context).pop(
      widget.initial.copyWith(
        requiredCount: _requiredCount,
        minAmountCents: amount,
        adminsMayValidate: _adminsMayValidate,
        eligibleAdminIds: switch (_scope) {
          _ when _keepsScope => widget.initial.eligibleAdminIds,
          ValidatorScope.listed => _selectedPeople.toList()..sort(),
          ValidatorScope.members => const [],
          _ => _adminsMayValidate
              ? (_selectedAdminIds.toList()..sort())
              : const [],
        },
        validatorScope:
            _keepsScope ? widget.initial.validatorScope : _scope.wire,
        ownerRequired: _ownerRequired,
        autoValidateAdmin: _offersAutoValidation && _autoValidateAdmin,
        autoValidateOwner: _offersAutoValidation && _autoValidateOwner,
        ownerMaySelfValidate: _ownerMaySelfValidate,
        sequential: _sequential,
      ),
    );
  }

  /// The amount from which on the policy holds the act; empty means every
  /// amount.
  Widget _amountField(AppLocalizations l10n) => Padding(
        key: _amountPlace,
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: AppAmountField(
          key: const Key('validation-min-amount'),
          controller: _minAmount,
          currency: widget.currency,
          allowNegative: false,
          locale: _amountLocale,
          showProblem: _amountRefused,
          label: l10n.validationMinAmount,
          helper: l10n.validationMinAmountDesc,
        ),
      );

  /// Which admins may validate: all of them (none picked), or the ones picked.
  Widget _adminChips(AppLocalizations l10n) => AppFilterChips<String?>(
        key: const ValueKey('policy-editor-sheet-admins'),
        choices: [
          AppChoice(
            value: null,
            key: const ValueKey('policy-editor-sheet-validation-all-admins'),
            label: l10n.validationAllAdmins,
          ),
          for (final admin in widget.admins)
            AppChoice(
              value: admin.id,
              key: ValueKey('policy-editor-sheet-admin-${admin.id}'),
              label: admin.name,
            ),
        ],
        selected: _selectedAdminIds.isEmpty ? const {null} : _selectedAdminIds,
        onToggled: (id) => setState(() {
          if (id == null) {
            _selectedAdminIds.clear();
          } else if (!_selectedAdminIds.remove(id)) {
            _selectedAdminIds.add(id);
          }
          _notEnough = false;
        }),
      );

  /// What the rule keeps while its function is off, and who validates where that can be chosen.
  List<Widget> _whoValidates(AppLocalizations l10n) => [
        PolicyKeptChoices(
          policy: widget.initial,
          names: [
            for (final p in widget.people)
              if (_selectedPeople.contains(p.id)) p.name,
          ],
          currency: widget.currency,
          scopesOn: widget.scopesOn,
          chainOn: widget.chainOn,
        ),
        // #732 — who validates: the scope, then the persons.
        if (widget.scopesOn)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: ValidationScopePicker(
                scope: _scope,
                people: [
                  for (final p in widget.people) (id: p.id, name: p.name)
                ],
                selected: _selectedPeople,
                onScope: (v) => setState(() {
                  _scope = v;
                  _notEnough = false;
                }),
                onToggle: (id, {required selected}) => setState(() {
                  selected
                      ? _selectedPeople.add(id)
                      : _selectedPeople.remove(id);
                  _notEnough = false;
                }),
              ),
            ),
            HelpDot(l10n.helpHintMembersTip4Topic,
              anchor: HelpAnchor.validationWhoMay,
            ),
          ]),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: HelpDotTitle(
                  l10n.validationRequiredCount,
                  l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationRequiredCount,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('policy-editor-sheet-a11y-decrease'),
                      tooltip: l10n.a11yDecrease,
                      icon: const Icon(Icons.remove),
                      onPressed: _requiredCount > 1
                          ? () => setState(() {
                                _requiredCount--;
                                _notEnough = false;
                              })
                          : null,
                    ),
                    Text(
                      '$_requiredCount',
                      style: theme.textTheme.titleMedium,
                    ),
                    IconButton(
                      key: const ValueKey('policy-editor-sheet-a11y-increase'),
                      tooltip: l10n.a11yIncrease,
                      icon: const Icon(Icons.add),
                      onPressed: _requiredCount < _maxRequired
                          ? () => setState(() {
                                _requiredCount++;
                                _notEnough = false;
                              })
                          : null,
                    ),
                  ],
                ),
              ),
              ..._whoValidates(l10n),
              if (_scope == ValidatorScope.admins)
                HelpRow.toggle(
                  key: const ValueKey('policy-editor-sheet-validation-admins-may'),
                  contentPadding: EdgeInsets.zero,
                  title: l10n.validationAdminsMay,
                  topic: widget.scopesOn ? null : l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationWhoMay,
                  subtitle: _adminsMayValidate
                      ? null
                      : Text(l10n.validationOwnerOnly),
                  value: _adminsMayValidate,
                  onChanged: (value) => setState(() {
                    _adminsMayValidate = value;
                    _notEnough = false;
                  }),
                ),
              if (_scope == ValidatorScope.admins && _adminsMayValidate)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: _adminChips(l10n),
                ),
              HelpRow.toggle(
                key: const ValueKey('policy-editor-sheet-validation-owner-required'),
                contentPadding: EdgeInsets.zero,
                title: l10n.validationOwnerRequired,
                topic: l10n.helpHintValidationTopic,
                anchor: HelpAnchor.validationOwnerRequired,
                value: _ownerRequired,
                onChanged: (value) =>
                    setState(() => _ownerRequired = value),
              ),
              // #840 — the rule that holds whatever else is set, stated
              // where it is decided instead of only in the guide.
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Text(
                  l10n.validationNoSelfDesc,
                  key: const Key('validation-no-self'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              if (widget.chainOn) ...[
                HelpRow.toggle(
                  key: const Key('validation-owner-self'),
                  contentPadding: EdgeInsets.zero,
                  title: l10n.validationOwnerSelf,
                  topic: l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationOwnerSelf,
                  subtitle: Text(
                    l10n.validationOwnerSelfDesc,
                  ),
                  value: _ownerMaySelfValidate,
                  onChanged: (value) =>
                      setState(() => _ownerMaySelfValidate = value),
                ),
                if (_amountDomain) _amountField(l10n),
                HelpRow.toggle(
                  key: const Key('validation-sequential'),
                  contentPadding: EdgeInsets.zero,
                  title: l10n.validationSequential,
                  topic: l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationSequential,
                  subtitle: Text(
                    l10n.validationSequentialDesc,
                  ),
                  value: _sequential,
                  onChanged: (value) =>
                      setState(() => _sequential = value),
                ),
              ],
              // #629 — booking deletions only, both OFF by default.
              if (_offersAutoValidation) ...[
                HelpRow.toggle(
                  key: const Key('auto-validate-owner'),
                  contentPadding: EdgeInsets.zero,
                  title: l10n.validationAutoValidateOwner,
                  topic: l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationAutoOwner,
                  subtitle: Text(
                    l10n.validationAutoValidateDesc,
                  ),
                  value: _autoValidateOwner,
                  onChanged: (value) =>
                      setState(() => _autoValidateOwner = value),
                ),
                HelpRow.toggle(
                  key: const Key('auto-validate-admin'),
                  contentPadding: EdgeInsets.zero,
                  title: l10n.validationAutoValidateAdmin,
                  topic: l10n.helpHintValidationTopic,
                  anchor: HelpAnchor.validationAutoAdmin,
                  value: _autoValidateAdmin,
                  onChanged: (value) =>
                      setState(() => _autoValidateAdmin = value),
                ),
              ],
              if (_notEnough)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    l10n.validationNotEnough,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              // one below the other where large text leaves no room side by side
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  TextButton(
                    key: const ValueKey('policy-editor-sheet-cancel'),
                    // A changed rule asks before it is left, as every other way out does.
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: Text(l10n.commonCancel),
                  ),
                  FilledButton(
                    key: const ValueKey('policy-editor-sheet-save'),
                    onPressed: _save,
                    child: Text(l10n.commonSave),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
