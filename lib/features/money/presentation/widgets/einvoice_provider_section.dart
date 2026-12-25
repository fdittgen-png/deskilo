// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/einvoice_gateway.dart';
import '../../domain/french_platform.dart';
import 'french_platform_fields.dart';

/// #2358 — the connector the space sends through, and the fields that
/// connector needs. Holds its own controllers so the screen only asks it
/// for [values] when it saves.
class EInvoiceProviderForm {
  EInvoiceProvider provider = EInvoiceProvider.generic;
  final Map<String, TextEditingController> _fields = {};

  /// Which French platform is chosen; it says something only while [provider] is the French one.
  FrenchPlatform get frenchPlatform => _frenchPlatform;
  FrenchPlatform _frenchPlatform = FrenchPlatform.superPdp;

  /// The addresses the French access is stored with, in their own spelling; empty while none is stored.
  Map<String, String> _storedAddresses = const {};

  /// Whether something is stored for the test environment of the French platform.
  bool _testStored = false;

  /// Whether a save was refused for what is missing: from then on the fields say it.
  bool _refused = false;

  /// #5148 — rings when any of the connector's fields is typed in, so the screen's leave question follows them.
  final _changes = _Changes();
  Listenable get changes => _changes;

  TextEditingController controllerFor(String field) =>
      _fields.putIfAbsent(field, () => TextEditingController()..addListener(_changes.ring));

  /// Chooses the French platform. The addresses of the one do not stay in the fields of the other.
  set frenchPlatform(FrenchPlatform platform) {
    _frenchPlatform = platform;
    _refused = false;
    if (platform != FrenchPlatform.other) return;
    for (final MapEntry(key: field, value: address) in FrenchPlatform.superPdp.preset.entries) {
      final controller = controllerFor(field.wire);
      if (platformAddress(controller.text) == platformAddress(address)) controller.clear();
    }
  }

  bool get _isSuperPdp => provider == EInvoiceProvider.frPa && _frenchPlatform == FrenchPlatform.superPdp;

  /// Whether a French platform is stored, by [status], and still the one chosen.
  bool keepsFrench(EInvoiceProviderStatus status) =>
      status.configured && status.provider == EInvoiceProvider.frPa && provider == EInvoiceProvider.frPa;

  /// The fields a person fills in for the chosen connector.
  List<EInvoiceField> get askedFields =>
      provider == EInvoiceProvider.frPa ? _frenchPlatform.asked : provider.fields;

  /// Whether the test environment has fields of its own: at SUPER PDP the account decides whether it is a test, so they
  /// show only where something is stored in them.
  bool get showsTestFields => !_isSuperPdp || _testStored;

  /// Whether the French access stays at the addresses it is stored with, so that its stored secret stays too.
  bool get keepsAddresses {
    if (provider != EInvoiceProvider.frPa) return true;
    return FrenchPlatform.superPdp.preset.keys.every((f) => _addressOf(f) == (_storedAddresses[f.wire] ?? ''));
  }

  /// The address that is saved for [field]: SUPER PDP's own, in the spelling it is stored in where it is stored.
  String _addressOf(EInvoiceField field) {
    if (!_isSuperPdp) return controllerFor(field.wire).text.trim();
    final stored = _storedAddresses[field.wire] ?? '';
    final own = _frenchPlatform.preset[field]!;
    // the server ends a stored secret when an address changes by a letter
    return platformAddress(stored) == platformAddress(own) ? stored : own;
  }

  /// What keeps the French access from being saved, by field; [secretsSet] names the stored secrets.
  Map<EInvoiceField, FrenchPlatformProblem> problems(List<String> secretsSet) => provider != EInvoiceProvider.frPa
      ? const {}
      : frenchPlatformProblems(
          platform: _frenchPlatform,
          values: values(),
          secretStored: secretsSet.contains(EInvoiceField.clientSecret.wire),
          addressesKept: keepsAddresses,
        );

  /// The problems the fields say: none before a save was refused for them.
  Map<EInvoiceField, FrenchPlatformProblem> shownProblems(List<String> secretsSet) =>
      _refused ? problems(secretsSet) : const {};

  /// Checks before a save; the first problem, or null when it can be saved.
  FrenchPlatformProblem? check(List<String> secretsSet) {
    final found = problems(secretsSet);
    _refused = found.isNotEmpty;
    return found.values.firstOrNull;
  }

  /// Takes note that what the form holds is stored now.
  void saved() {
    if (provider == EInvoiceProvider.frPa) _keepAddresses(values());
    clearSecrets();
  }

  /// Remembers the addresses of [stored] as the ones the access is stored with.
  void _keepAddresses(Map<String, String> stored) => _storedAddresses = {
    for (final field in FrenchPlatform.superPdp.preset.keys) field.wire: stored[field.wire] ?? '',
  };

  /// Fills the non-secret fields the server echoes back.
  void load(EInvoiceProviderStatus status) {
    provider = status.provider == EInvoiceProvider.unknown ? EInvoiceProvider.generic : status.provider;
    // the address fields are shared with the other connectors: only a French access says which French platform it is
    if (provider == EInvoiceProvider.frPa) {
      _frenchPlatform = FrenchPlatform.of(status.fields);
      _keepAddresses(status.fields);
      _testStored = EInvoiceProvider.frPa.fields.any(
        (f) => status.secretsSet.contains(f.testKey) || (status.fields[f.testKey] ?? '').isNotEmpty,
      );
    }
    for (final p in EInvoiceProvider.offered) {
      for (final field in p.fields) {
        if (field.secret) continue;
        controllerFor(field.wire).text = status.fields[field.wire] ?? '';
        controllerFor(field.testKey).text = status.fields[field.testKey] ?? '';
      }
    }
  }

  /// The provider and its fields, for set_einvoice_credentials. A blank
  /// field keeps its stored value there (0071's merge), so a secret is
  /// never re-typed to change an address. The generic connector's own
  /// fields stay with the screen that always had them.
  Map<String, String> values() => {
    'provider': provider.wire,
    if (provider != EInvoiceProvider.generic)
      for (final field in provider.fields) ...{
        field.wire: _isSuperPdp && _frenchPlatform.preset.containsKey(field)
            ? _addressOf(field)
            : controllerFor(field.wire).text.trim(),
        // #3882 — the test environment's twin, kept apart from production.
        if (showsTestFields) field.testKey: controllerFor(field.testKey).text.trim(),
      },
  };

  void clearSecrets() {
    for (final field in EInvoiceField.values.where((f) => f.secret)) {
      _fields[field.wire]?.clear();
      _fields[field.testKey]?.clear();
    }
  }

  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    _changes.dispose();
  }
}

class _Changes extends ChangeNotifier {
  void ring() => notifyListeners();
}

/// A connector's name; one this app does not know is said neutrally, never as the generic one.
String eInvoiceProviderName(AppLocalizations l10n, EInvoiceProvider provider) => switch (provider) {
  EInvoiceProvider.generic => l10n.eInvoiceProviderGeneric,
  EInvoiceProvider.peppol => l10n.eInvoiceProviderPeppol,
  EInvoiceProvider.frPa => l10n.eInvoiceProviderFrPa,
  EInvoiceProvider.itSdi => l10n.eInvoiceProviderItSdi,
  EInvoiceProvider.plKsef => l10n.eInvoiceProviderPlKsef,
  EInvoiceProvider.roEfactura => l10n.eInvoiceProviderRoEfactura,
  EInvoiceProvider.esVerifactu => l10n.eInvoiceProviderEsVerifactu,
  EInvoiceProvider.unknown => l10n.eInvoiceProviderUnknown,
};

String eInvoiceFieldLabel(AppLocalizations l10n, EInvoiceField field) => switch (field) {
  EInvoiceField.endpoint => l10n.einvoiceConfigEndpoint,
  EInvoiceField.authValue => l10n.einvoiceConfigToken,
  EInvoiceField.baseUrl => l10n.eInvoiceFieldBaseUrl,
  EInvoiceField.apiKey => l10n.eInvoiceFieldApiKey,
  EInvoiceField.legalEntityId => l10n.eInvoiceFieldLegalEntityId,
  EInvoiceField.tokenUrl => l10n.eInvoiceFieldTokenUrl,
  EInvoiceField.clientId => l10n.eInvoiceFieldClientId,
  EInvoiceField.clientSecret => l10n.eInvoiceFieldClientSecret,
  EInvoiceField.loginUrl => l10n.eInvoiceFieldLoginUrl,
  EInvoiceField.username => l10n.eInvoiceFieldUsername,
  EInvoiceField.password => l10n.eInvoiceFieldPassword,
  EInvoiceField.nip => l10n.eInvoiceFieldNip,
  EInvoiceField.ksefToken => l10n.eInvoiceFieldKsefToken,
  EInvoiceField.cif => l10n.eInvoiceFieldCif,
  EInvoiceField.accessToken => l10n.eInvoiceFieldAccessToken,
  EInvoiceField.clientCertificate => l10n.eInvoiceFieldClientCertificate,
  EInvoiceField.privateKey => l10n.eInvoiceFieldPrivateKey,
};

/// The picker and, for a named connector, its fields. The generic
/// connector's fields are the screen's own (they predate this section).
class EInvoiceProviderSection extends StatelessWidget {
  const EInvoiceProviderSection({
    super.key,
    required this.form,
    required this.secretsSet,
    required this.onChanged,
  });

  final EInvoiceProviderForm form;
  final List<String> secretsSet;
  final ValueChanged<EInvoiceProvider> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final provider = form.provider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownField<EInvoiceProvider>(
          key: const ValueKey('einvoice-provider'),
          value: provider,
          label: l10n.eInvoiceProviderLabel,
          items: [for (final option in EInvoiceProvider.offered) (option, eInvoiceProviderName(l10n, option))],
          onChanged: (value) {
            if (value == null) return;
            form.provider = value;
            onChanged(value);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.eInvoiceProviderHelp,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (provider == EInvoiceProvider.frPa)
          FrenchPlatformChoice(
            platform: form.frenchPlatform,
            onChosen: (platform) {
              form.frenchPlatform = platform;
              onChanged(provider);
            },
          ),
        // the fields say what is missing while it is typed, once a save was refused for it
        if (provider != EInvoiceProvider.generic)
          ListenableBuilder(
            listenable: form.changes,
            builder: (context, _) {
              final problems = form.shownProblems(secretsSet);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in form.askedFields) ...[
                    const SizedBox(height: AppSpacing.md),
                    _field(l10n, field, field.wire, problem: problems[field]),
                  ],
                ],
              );
            },
          ),
        if (provider != EInvoiceProvider.generic && form.showsTestFields) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.eInvoiceTestFieldsTitle,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.eInvoiceTestFieldsHelp,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final field in provider.fields) ...[
            const SizedBox(height: AppSpacing.md),
            _field(l10n, field, field.testKey, test: true),
          ],
        ],
      ],
    );
  }

  /// One connector field: [field] its base name, [key] the key it is saved
  /// under. The test twin is obscured when its base is, and never logged.
  Widget _field(
    AppLocalizations l10n,
    EInvoiceField field,
    String key, {
    bool test = false,
    FrenchPlatformProblem? problem,
  }) {
    final secret = field.secret;
    final label = eInvoiceFieldLabel(l10n, field);
    final String? sandbox = form.provider.sandbox[field];
    return AppTextField(
      key: ValueKey('einvoice-provider-$key'),
      controller: form.controllerFor(key),
      label: test ? l10n.eInvoiceTestFieldLabel(label) : label,
      error: problem == null ? null : frenchPlatformProblemText(l10n, problem),
      obscureText: secret,
      keyboardType: field.url
          ? TextInputType.url
          : TextInputType.text,
      // A stored secret says it is set. The documented sandbox address is
      // offered on the test twin only: typed in the production field it was
      // sent, and recorded, as production.
      helper: secret && secretsSet.contains(key) && (test || form.keepsAddresses)
          ? l10n.eInvoiceFieldSecretSet
          : (test ? sandbox : null),
    );
  }
}
