// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/country/country_catalog.dart';
import '../../domain/invitation_message.dart';
import '../../domain/new_member_defaults.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_settings_save.dart';

/// #2494 — what the owner types on the settings screen before Save:
/// identity (country/currency/time zone, #153), the address, the invitation drafts per language (#486), desk
/// transparency (0040) and the new-member defaults (#1294). The State
/// owns one and rebuilds around its changes.
class WorkspaceSettingsForm {
  final currency = TextEditingController();
  final timezone = TextEditingController();
  final workspaceAddress = TextEditingController();
  final invitationTemplate = TextEditingController();
  // 0040 — desk fill opacity percentage (20..100); rides the Save button.
  int deskOpacity = 100;
  // #1294 — what a newly joining member starts with; rides the Save too.
  // #1563 — null until the separate read lands: never send a fallback.
  NewMemberDefaults? newMemberDefaults;
  String? countryCode;

  /// What the country lookup holds: the accepted [countryCode], or what the
  /// owner is typing or has just picked and the screen has not yet accepted.
  final country = TextEditingController();

  /// Why the country cannot be saved as the lookup holds it; null when it
  /// can. A notifier, so the field shows it without rebuilding the screen.
  final countryError = ValueNotifier<String?>(null);
  // #486 — the workspace's own language ('' = sender's app language)
  // and the per-language invitation drafts the chips page through.
  String defaultLocale = '';
  // #3852 — the paper of the documents; null follows the country. A
  // notifier, so a choice reaches the Save without rebuilding the screen.
  final paper = ValueNotifier<Paper?>(null);
  String templateLang = 'en';
  final Map<String, String> templateDrafts = {};

  static const Map<String, String> languages = {
    'en': 'English',
    'fr': 'Français',
    'de': 'Deutsch',
    'es': 'Español',
    'it': 'Italiano',
  };

  /// Seed the form ONCE from the loaded workspace; later rebuilds must
  /// not clobber the owner's in-progress edits.
  bool _seeded = false;

  /// #1451 — the workspace row's version when the form was filled.
  DateTime? openedAt;
  bool _seededDefaults = false;

  /// Fills the form from [workspace] the first time it arrives.
  void seedOnce(Workspace workspace) {
    if (_seeded) return _follow(workspace);
    _seeded = true;
    _row = _rowOf(workspace);
    countryCode = workspace.countryCode;
    country.text = workspace.countryCode;
    countryError.value = null;
    currency.text = workspace.currencyCode;
    timezone.text = workspace.timezone;
    // #486 — one draft per language (invitationDraftsOf).
    templateDrafts.addAll(invitationDraftsOf(
      workspace.invitationTemplates,
      legacy: workspace.invitationTemplate,
      languages: languages.keys,
    ));
    defaultLocale = workspace.defaultLocale;
    paper.value = Paper.fromWire(workspace.paper);
    templateLang = languages.containsKey(defaultLocale) ? defaultLocale : 'en';
    workspaceAddress.text = workspace.address;
    invitationTemplate.text = templateDrafts[templateLang] ?? '';
    deskOpacity = workspace.deskOpacity;
    openedAt = workspace.system.modifiedAt;
    _saved = _snapshot();
  }

  /// The values of the row this form was filled from, spelled for comparison.
  String _row = '';

  /// What the Save compares with the row, as [workspace] has it now.
  static String _rowOf(Workspace workspace) => jsonEncode([
    workspace.countryCode, workspace.currencyCode, workspace.timezone, workspace.address, workspace.defaultLocale,
    workspace.paper, workspace.deskOpacity, workspace.invitationTemplate, workspace.invitationTemplates,
  ]);

  /// Set by a change of the WhatsApp groups on this page: the next row read may only be younger because of it.
  bool groupsChanged = false;

  /// A change of a WhatsApp group made here can stamp the row anew. When nothing this form saves has moved with it, the new stamp is
  /// the one the next Save names; otherwise the Save is refused as for any other change.
  void _follow(Workspace workspace) {
    if (!groupsChanged || workspace.system.modifiedAt == openedAt) return;
    groupsChanged = false;
    if (_rowOf(workspace) == _row) openedAt = workspace.system.modifiedAt;
  }

  /// What the form held when it was last loaded or saved (#3072).
  String _saved = '';

  /// Everything the Save would send, spelled for comparison.
  String _snapshot() =>
      jsonEncode(toSave(countryCode ?? '').toSettings());

  /// Whether what the Save would send differs from what is stored.
  bool get _differs => _saved.isNotEmpty && _snapshot() != _saved;

  /// Whether the form holds edits that were not saved. A country being typed
  /// counts from its first letter: the Save settles it or refuses it.
  bool get isDirty =>
      _differs || (_saved.isNotEmpty && !holdsAcceptedCountry);

  /// The Save went through and [workspace] is what it wrote: the next one compares with that.
  void savedAs(Workspace workspace) {
    openedAt = workspace.system.modifiedAt;
    _row = _rowOf(workspace);
    markSaved();
  }

  /// The form now matches what is stored: loaded, or just saved.
  void markSaved() {
    _saved = _snapshot();
    _marks.value++;
  }

  /// Counts the times the form was marked saved, so a listener sees it.
  final _marks = ValueNotifier<int>(0);

  /// The typed fields and the marking, for a listener that must follow
  /// every keystroke and every Save.
  late final Listenable changes = Listenable.merge([
    country, currency, timezone, workspaceAddress,
    invitationTemplate, paper, _marks,
  ]);

  /// #1294 / #1563 — the defaults live in billing_rules, read separately;
  /// seeded once, like the rest.
  void seedDefaultsOnce(NewMemberDefaults? loaded) {
    if (loaded == null || _seededDefaults) return;
    _seededDefaults = true;
    final clean = !_differs;
    newMemberDefaults = loaded;
    if (clean) _saved = _snapshot();
  }

  /// The next build fills the form again (after an import).
  void reseed() => _seeded = false;

  /// Stash the visible template into its language's draft, then show
  /// [lang]'s draft.
  void switchTemplateLang(String lang) {
    templateDrafts[templateLang] = invitationTemplate.text;
    templateLang = lang;
    invitationTemplate.text = templateDrafts[lang] ?? '';
  }

  /// Re-default currency and zone from the catalog (spec §3); the owner
  /// can still override the currency before saving.
  void pickCountry(String code) {
    countryCode = code;
    this.country.text = code;
    countryError.value = null;
    // #5115 -- only a listed country re-defaults them; nothing is read from another
    final country = CountryCatalog.lookup(code);
    if (country == null) return;
    currency.text = country.currencyCode;
    timezone.text = country.defaultTimezone;
    // #3852 — a paper the new country does not use follows it instead.
    if (!country.papers.contains(paper.value)) paper.value = null;
  }

  /// Shows the accepted country in the lookup again, after a declined pick.
  void showAcceptedCountry() => country.text = countryCode ?? '';

  /// Whether the lookup holds the accepted country, a stored one the
  /// catalogue does not list included (it saves unchanged). A listed country
  /// typed and not yet left is settled by the lookup when the form is
  /// validated, so what is left here is a text that names no country, which
  /// Save refuses.
  bool get holdsAcceptedCountry => country.text.trim() == (countryCode ?? '');

  /// #1451 — the one save command, against the version the form was
  /// opened on. The visible template is stashed first; empty drafts mean
  /// "built-in message for that language".
  WorkspaceSettingsSave toSave(String code) {
    templateDrafts[templateLang] = invitationTemplate.text;
    return WorkspaceSettingsSave(
      expectedModifiedAt: openedAt,
      countryCode: code,
      currencyCode: currency.text.trim(),
      timezone: timezone.text.trim(),
      address: workspaceAddress.text.trim(),
      defaultLocale: defaultLocale,
      paper: paper.value?.wire ?? '',
      deskOpacity: deskOpacity,
      invitationTemplates: Map.of(templateDrafts),
      // a rule nobody set stays unset: the product's own start is not a choice
      newMemberDefaults: newMemberDefaults?.configured ?? false ? newMemberDefaults : null,
    );
  }

  void dispose() {
    country.dispose();
    countryError.dispose();
    currency.dispose();
    timezone.dispose();
    workspaceAddress.dispose();
    invitationTemplate.dispose();
    paper.dispose();
    _marks.dispose();
  }
}
