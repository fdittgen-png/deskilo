// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "name, country and time zone": the settings screen's own
// country, currency, time zone and language pickers, prefilled from the
// workspace, confirmed through [SaveWorkspaceBasics]. Beside them a date,
// a time and an amount as members will read them in the chosen locale,
// currency and time zone, redrawn as the owner picks. What the owner picks
// and has not saved is kept as the step's draft on the server (#2869):
// reopening the page, here or on another device, puts it back over the
// stored values; Save applies it and drops it. Once the space has issued a
// document or recorded money the country and the currency are fixed
// (0399): both show as stored, cannot be picked, and say why; before that,
// saving a new country or currency first names what will become fixed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/country/country_catalog.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/workspace_locale_fields.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/country_field.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/lock_confirm.dart';
import '../../../../core/ui/setup_draft_form.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/save_workspace_basics.dart';
import '../../domain/feature_countries.dart';
import '../../domain/workspace.dart';
import '../../providers/country_choice_notice.dart';
import '../../providers/workspace_providers.dart';
import '../country_change_confirm.dart';
import 'business_icon_tile.dart';
import 'business_kind_sheet.dart';
import 'invitation_text.dart';
import 'setup_basics_preview.dart';
import 'setup_draft_frame.dart';

class SetupBasicsStep extends ConsumerStatefulWidget {
  const SetupBasicsStep({
    super.key,
    required this.workspace,
    this.moneyLocaleLocked = false,
  });
  final Workspace workspace;

  /// The space has issued a document or recorded money: its country and
  /// currency stay as stored.
  final bool moneyLocaleLocked;

  @override
  ConsumerState<SetupBasicsStep> createState() => _SetupBasicsStepState();
}

class _SetupBasicsStepState extends ConsumerState<SetupBasicsStep> {
  final _formKey = GlobalKey<FormState>();
  late final _country = ValueNotifier<String>(widget.workspace.countryCode);

  /// What the country lookup holds: the accepted [_country], or what the
  /// owner is typing or has just picked and the step has not yet accepted.
  late final _countryText = TextEditingController(text: _country.value);

  /// Why the country cannot be saved as the lookup holds it; null when it can.
  final _countryError = ValueNotifier<String?>(null);
  late final _currency = TextEditingController(
    text: widget.workspace.currencyCode,
  );
  late final _timezone = TextEditingController(text: widget.workspace.timezone);
  late final _language = ValueNotifier<String>(widget.workspace.defaultLocale);
  final _busy = ValueNotifier<bool>(false);

  late final _draft = SetupDraftForm(
    edits: Listenable.merge([_country, _currency, _timezone, _language]),
    answers: () => _answers.toDraft(),
    fill: (answers) => _fill(
      answers == null ? _stored : WorkspaceBasics.fromDraft(answers, _stored),
    ),
  );

  WorkspaceBasics get _answers => WorkspaceBasics(
    countryCode: _country.value,
    currencyCode: _currency.text,
    timezone: _timezone.text,
    language: _language.value,
  );

  WorkspaceBasics get _stored => WorkspaceBasics(
    countryCode: widget.workspace.countryCode,
    currencyCode: widget.workspace.currencyCode,
    timezone: widget.workspace.timezone,
    language: widget.workspace.defaultLocale,
  );

  void _fill(WorkspaceBasics basics) {
    final locked = widget.moneyLocaleLocked;
    _country.value = locked ? _stored.countryCode : basics.countryCode;
    _currency.text = locked ? _stored.currencyCode : basics.currencyCode;
    _timezone.text = basics.timezone;
    _language.value = basics.language;
  }

  @override
  void initState() {
    super.initState();
    _country.addListener(_showCountry);
  }

  /// Shows the accepted country in the lookup: after a draft is put back,
  /// after the lock restores the stored one, and after a declined pick.
  void _showCountry() {
    if (_countryText.text != _country.value) _countryText.text = _country.value;
  }

  @override
  void didUpdateWidget(SetupBasicsStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Known to be fixed only now: whatever a draft put back gives way.
    if (widget.moneyLocaleLocked && !oldWidget.moneyLocaleLocked) {
      _fill(_answers);
    }
  }

  @override
  void dispose() {
    _country.dispose();
    _countryText.dispose();
    _countryError.dispose();
    _currency.dispose();
    _timezone.dispose();
    _language.dispose();
    _busy.dispose();
    super.dispose();
  }

  /// As on the settings screen (#2454): a country that does not offer a
  /// feature that is on asks first; the currency and the zone re-default
  /// from the catalogue, and the owner can still change them.
  /// A declined change puts the accepted country back in the lookup.
  /// True when the country was taken.
  Future<bool> _pickCountry(String code) async {
    _countryError.value = null;
    final lost = featuresLostInCountry(
      ref.read(enabledFeaturesSyncProvider),
      code,
    );
    if (lost.isNotEmpty && !await confirmCountryChange(context, code, lost)) {
      _showCountry();
      return false;
    }
    _country.value = code;
    // #5115 -- only a listed country re-defaults them; nothing is read from another
    if (CountryCatalog.lookup(code) case final country?) {
      _currency.text = country.currencyCode;
      _timezone.text = country.defaultTimezone;
    }
    return true;
  }

  /// The country the lookup settled during this Save's validation (typed,
  /// the focus still in the field), while its question may be unanswered.
  Future<bool>? _countryPick;

  /// Before money is recorded, a new country or currency first names what
  /// will become fixed; true when the save may go ahead.
  Future<bool> _confirmLocale(WorkspaceBasics answers) async {
    final moves =
        answers.countryCode != _stored.countryCode ||
        answers.currencyCode.trim() != _stored.currencyCode;
    if (!moves || widget.moneyLocaleLocked) return true;
    final l10n = context.l10n;
    return confirmBeforeLock(
      context,
      l10n.setupLockMoneyLocaleConfirm(
        localizedCountryName(l10n, answers.countryCode),
        answers.currencyCode.trim(),
      ),
    );
  }

  /// Whether the lookup holds the accepted country: a country it settled
  /// during validation (Save pressed while the field still had the focus)
  /// is answered first, and a declined one saves nothing. A text that names
  /// no country is refused in the field; a stored country the catalogue
  /// does not list is the accepted one and saves unchanged.
  Future<bool> _countryAccepted() async {
    final pick = _countryPick;
    if (pick != null && !await pick) return false;
    if (!mounted) return false;
    if (_countryText.text.trim() == _country.value) return true;
    _countryError.value = context.l10n.masterDataUnlisted;
    return false;
  }

  Future<void> _save() async {
    _countryPick = null;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!await _countryAccepted() || !mounted) return;
    final l10n = context.l10n;
    final answers = _answers;
    if (!await _confirmLocale(answers) || !mounted) return;
    _busy.value = true;
    final saves = SavedTables(ref, const ['workspaces']);
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'setup basics save failed',
      errorText: l10n.setupBasicsSaveFailed,
      action: () =>
          ref.read(saveWorkspaceBasicsProvider).save(widget.workspace, answers),
    );
    // Every surface that formats money or time watches the workspace
    // chain: it reads the row again whether or not both writes landed.
    unawaited(saves.refresh());
    if (!mounted) return;
    _busy.value = false;
    if (!ok) return;
    AppSnack.success(context, l10n.workspaceSettingsSaved);
    // Applied: the answers are configuration now, not a draft.
    await _draft.applied();
  }

  @override
  Widget build(BuildContext context) {
    final preview = ListenableBuilder(
      listenable: Listenable.merge([_country, _currency, _timezone, _language]),
      builder: (context, _) => SetupBasicsPreview(
        countryCode: _country.value,
        currencyCode: _currency.text.trim(),
        timezone: _timezone.text.trim(),
        language: _language.value,
      ),
    );
    return SetupStepLayout(
      form: Form(
        key: _formKey,
        child: SetupDraftFrame(
          workspaceId: widget.workspace.id,
          step: 'basics',
          form: _draft,
          child: ListenableBuilder(
            listenable: Listenable.merge([_busy, _countryError]),
            builder: (context, _) => _BasicsForm(
              name: widget.workspace.name,
              country: _country,
              countryText: _countryText,
              countryError: _countryError.value,
              currency: _currency,
              timezone: _timezone,
              language: _language,
              busy: _busy.value,
              lockReason: widget.moneyLocaleLocked
                  ? context.l10n.setupLockMoneyLocaleFixed
                  : null,
              onCountry: widget.moneyLocaleLocked ? null : (code) => _countryPick = _pickCountry(code),
              onSave: _save,
            ),
          ),
        ),
      ),
      preview: preview,
    );
  }
}

class _BasicsForm extends StatelessWidget {
  const _BasicsForm({
    required this.name,
    required this.country,
    required this.countryText,
    required this.countryError,
    required this.currency,
    required this.timezone,
    required this.language,
    required this.busy,
    required this.lockReason,
    required this.onCountry,
    required this.onSave,
  });

  final String name;
  /// The accepted country, which keys the lookup and the coverage notice.
  final ValueNotifier<String> country;

  /// What the country lookup holds.
  final TextEditingController countryText;

  /// Why the country cannot be saved as the lookup holds it.
  final String? countryError;
  final TextEditingController currency;
  final TextEditingController timezone;
  final ValueNotifier<String> language;
  final bool busy;

  /// Why the country and the currency are fixed (0399); null while open.
  final String? lockReason;

  /// Null while the country is fixed.
  final ValueChanged<String>? onCountry;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.setupStepHint('basics')),
        const SizedBox(height: AppSpacing.lg),
        // #3549 — the first question: what kind of business it is.
        const BusinessKindTile(),
        const BusinessIconTile(),
        Text(
          name,
          key: const ValueKey('setup-basics-name'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        // The text field is keyed on the accepted code, so a test or the
        // recorder finds the field by the country the step holds.
        ValueListenableBuilder<String>(
          valueListenable: country,
          builder: (context, code, _) => CountryField(
            controller: countryText,
            textKey: ValueKey('setup-basics-country-$code'),
            helper: lockReason,
            error: countryError,
            enabled: !busy && onCountry != null,
            onPicked: onCountry,
          ),
        ),
        // One sentence on what works in the chosen country, before the owner saves it: the choice is the moment the
        // reason matters, and a later screen would show it after the country is fixed.
        Consumer(
          builder: (context, ref, _) => switch (ref.watch(countryChoiceNoticeProvider)) {
            final notice? => ValueListenableBuilder<String>(
              valueListenable: country,
              builder: (context, code, _) => Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: notice(code),
              ),
            ),
            null => const SizedBox.shrink(),
          },
        ),
        const SizedBox(height: AppSpacing.md),
        WorkspaceLocaleFields(
          currency: currency,
          timezone: timezone,
          enabled: !busy,
          currencyLocked: lockReason != null,
          onTimezonePicked: (zone) => timezone.text = zone,
        ),
        const SizedBox(height: AppSpacing.md),
        // Re-keyed on the value, as the country: a restored draft has to
        // show in a field that reads its initial value once.
        ValueListenableBuilder<String>(
          valueListenable: language,
          builder: (context, current, _) => KeyedSubtree(
            key: ValueKey('setup-basics-language-$current'),
            child: AppDropdownField<String>(
              key: const ValueKey('setup-basics-language'),
              label: l10n.workspaceLanguageLabel,
              helper: l10n.workspaceLanguageHelper,
              value: inviteLanguages.containsKey(current) ? current : '',
              items: [
                ('', l10n.workspaceLanguageUnset),
                for (final entry in inviteLanguages.entries) (entry.key, entry.value),
              ],
              onChanged: busy ? null : (value) => language.value = value ?? '',
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: const ValueKey('setup-basics-save'),
            onPressed: busy ? null : onSave,
            child: Text(l10n.commonSave),
          ),
        ),
      ],
    );
  }
}
