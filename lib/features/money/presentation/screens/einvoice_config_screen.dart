// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/form_scroll.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/jurisdiction/installed_coverage.dart';
import '../../domain/einvoice_gateway.dart';
import '../../providers/money_providers.dart';
import '../widgets/country_coverage_notice.dart';
import '../widgets/einvoice_inbox_section.dart';
import '../widgets/einvoice_provider_section.dart';
import '../widgets/einvoice_receiving_section.dart';
import '../widgets/french_platform_fields.dart';

/// Where the workspace's invoices are POSTED (0073) — owner-only.
///
/// Deliberately generic: France has no free public channel any more, so a
/// workspace works through a *plateforme agréée*; elsewhere it is a Peppol
/// access point or a national platform. They all accept an upload with a
/// credential, so that is what the app asks for — an endpoint and a token,
/// not a vendor list that would go stale.
///
/// The token goes to a deny-all table through an owner-gated RPC and never
/// comes back out: the screen can only report that one is stored.
class EInvoiceConfigScreen extends ConsumerStatefulWidget {
  const EInvoiceConfigScreen({super.key});

  @override
  ConsumerState<EInvoiceConfigScreen> createState() =>
      _EInvoiceConfigScreenState();
}

class _EInvoiceConfigScreenState extends ConsumerState<EInvoiceConfigScreen> {
  // #2358 — the connector and its own fields.
  final _providerForm = EInvoiceProviderForm();
  final _endpoint = TextEditingController();
  final _token = TextEditingController();
  final _header = TextEditingController();
  final _field = TextEditingController();
  // Test environments (#393): rehearsal endpoints beside the real one.
  final _uatEndpoint = TextEditingController();
  final _uatToken = TextEditingController();
  final _devEndpoint = TextEditingController();
  final _devToken = TextEditingController();
  // The customer's delivery service (#568): the second leg, its own
  // endpoint and credential.
  final _customerEndpoint = TextEditingController();
  final _customerToken = TextEditingController();
  final _customerHeader = TextEditingController();
  final _customerField = TextEditingController();
  bool _saving = false;

  /// How often the platform was saved or removed here: what was checked before is not said of what is stored now.
  int _saves = 0;
  bool _loaded = false;

  /// #5148 — what the form held when it was read or last saved; Back asks only over a change to it.
  Map<String, String>? _stored;

  /// Every value the form sends, as [_save] sends it.
  Map<String, String> _values() => {
    ..._providerForm.values(),
    'endpoint': _endpoint.text.trim(),
    // Blank keeps the stored token — the owner can change the
    // endpoint without re-typing a secret they cannot read.
    'auth_value': _token.text.trim(),
    'auth_header': _header.text.trim(),
    'field_name': _field.text.trim(),
    'endpoint_uat': _uatEndpoint.text.trim(),
    'auth_value_uat': _uatToken.text.trim(),
    'endpoint_dev': _devEndpoint.text.trim(),
    'auth_value_dev': _devToken.text.trim(),
    // #568 — the customer leg, same merge semantics.
    'customer_endpoint': _customerEndpoint.text.trim(),
    'customer_auth_value': _customerToken.text.trim(),
    'customer_auth_header': _customerHeader.text.trim(),
    'customer_field_name': _customerField.text.trim(),
  };

  bool get _dirty {
    final stored = _stored;
    if (stored == null) return false;
    final now = _values();
    return now.length != stored.length || now.entries.any((e) => stored[e.key] != e.value);
  }

  Listenable get _changes => Listenable.merge([
    _providerForm.changes,
    _endpoint, _token, _header, _field, _uatEndpoint, _uatToken, _devEndpoint, _devToken,
    _customerEndpoint, _customerToken, _customerHeader, _customerField,
  ]);

  @override
  void dispose() {
    _endpoint.dispose();
    _token.dispose();
    _header.dispose();
    _field.dispose();
    _uatEndpoint.dispose();
    _uatToken.dispose();
    _devEndpoint.dispose();
    _devToken.dispose();
    _customerEndpoint.dispose();
    _customerToken.dispose();
    _customerHeader.dispose();
    _customerField.dispose();
    _providerForm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final problem = _providerForm.check(ref.read(eInvoiceStatusProvider).value?.secretsSet ?? const []);
    if (problem != null) {
      setState(() {});
      AppSnack.error(context, frenchPlatformProblemText(l10n, problem));
      return;
    }
    setState(() => _saving = true);
    final saved = await runGuarded(
      context,
      domain: 'money',
      message: 'e-invoice platform save failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref.read(eInvoiceTransmissionsProvider).setEInvoiceCredentials(workspace.id, _values()),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    _token.clear();
    _uatToken.clear();
    _devToken.clear();
    _customerToken.clear();
    _providerForm.saved();
    _saves++;
    _stored = _values();
    ref
      ..invalidate(eInvoiceStatusProvider)
      ..invalidate(eInvoiceGatewayProvider);
    if (!mounted) return;
    AppSnack.success(context, l10n.einvoiceConfigSaved);
  }

  Future<void> _clear() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    if (!await runGuarded(
      context,
      domain: 'money',
      message: 'e-invoice platform clear failed',
      errorText: l10n.workspaceGenericError,
      action: () => ref
          .read(eInvoiceTransmissionsProvider)
          .clearEInvoiceCredentials(workspace.id),
    )) {
      return;
    }
    _endpoint.clear();
    _token.clear();
    _header.clear();
    _field.clear();
    _uatEndpoint.clear();
    _uatToken.clear();
    _devEndpoint.clear();
    _devToken.clear();
    _customerEndpoint.clear();
    _customerToken.clear();
    _customerHeader.clear();
    _customerField.clear();
    _providerForm.load(const EInvoiceProviderStatus(configured: false));
    _stored = _values();
    ref
      ..invalidate(eInvoiceStatusProvider)
      ..invalidate(eInvoiceGatewayProvider);
    if (!mounted) return;
    AppSnack.success(
      context,
      l10n.einvoiceConfigCleared,
    );
  }

  void _loadOnce(EInvoiceProviderStatus status) {
    if (_loaded) return;
    _loaded = true;
    _providerForm.load(status);
    _endpoint.text = status.fields['endpoint'] ?? '';
    _header.text = status.fields['auth_header'] ?? '';
    _field.text = status.fields['field_name'] ?? '';
    // Pre-0074 the server reports suffixed endpoints as secrets instead
    // of echoing them; the fields then simply start blank. Saving still
    // works — degraded read-back, never broken config.
    _uatEndpoint.text = status.fields['endpoint_uat'] ?? '';
    _devEndpoint.text = status.fields['endpoint_dev'] ?? '';
    // Pre-0112 the customer keys are classified secret the same way.
    _customerEndpoint.text = status.fields['customer_endpoint'] ?? '';
    _customerHeader.text = status.fields['customer_auth_header'] ?? '';
    _customerField.text = status.fields['customer_field_name'] ?? '';
    _stored = _values();
  }

  /// The check of the connection and the switch of receiving; null unless a French platform is stored and chosen.
  Widget? _receivingPart(EInvoiceProviderStatus status) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null || !_providerForm.keepsFrench(status)) return null;
    return ListenableBuilder(
      listenable: _changes,
      builder: (_, _) => EInvoiceReceivingSection(
        key: ValueKey('receiving-${workspace.id}-$_saves'),
        workspace: workspace,
        unsaved: _dirty,
      ),
    );
  }

  /// The generic connector's endpoint and credential fields.
  List<Widget> _genericFields(
    AppLocalizations l10n,
    EInvoiceProviderStatus status,
  ) =>
      [
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-endpoint'),
          controller: _endpoint,
          label: l10n.einvoiceConfigEndpoint,
          keyboardType: TextInputType.url,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceEndpoint,
            ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-token'),
          controller: _token,
          label: l10n.einvoiceConfigToken,
          obscureText: true,
          helper: status.secretsSet.contains('auth_value')
                ? (l10n.einvoiceConfigTokenSet)
                : null,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceToken,
            ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-header'),
          controller: _header,
          label: l10n.einvoiceConfigHeader,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceAuthHeader,
            ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-field'),
          controller: _field,
          label: l10n.einvoiceConfigField,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceFileField,
            ),
        ),
      ];

  /// The customer's own delivery service, beside the platform above.
  List<Widget> _customerFields(
    AppLocalizations l10n,
    EInvoiceProviderStatus status,
  ) =>
      [
        const SizedBox(height: AppSpacing.lg),
        Text(
          l10n.einvoiceCustomerSectionTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.einvoiceCustomerSectionHelp,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color:
                    Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-customer-endpoint'),
          controller: _customerEndpoint,
          label: l10n.einvoiceConfigEndpoint,
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-customer-token'),
          controller: _customerToken,
          label: l10n.einvoiceConfigToken,
          obscureText: true,
          helper: status.secretsSet.contains('customer_auth_value')
                    ? (l10n.einvoiceConfigTokenSet)
                    : null,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-customer-header'),
          controller: _customerHeader,
          label: l10n.einvoiceConfigHeader,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-customer-field'),
          controller: _customerField,
          label: l10n.einvoiceConfigField,
        ),
      ];

  /// The rehearsal endpoints beside the real one.
  List<Widget> _testEnvFields(
    AppLocalizations l10n,
    EInvoiceProviderStatus status,
  ) =>
      [
        const SizedBox(height: AppSpacing.lg),
        Text(
          l10n.einvoiceTestEnvsTitle,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.einvoiceTestEnvsHelp,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-endpoint-uat'),
          controller: _uatEndpoint,
          label: l10n.einvoiceUatEndpoint,
          keyboardType: TextInputType.url,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceUat,
            ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-token-uat'),
          controller: _uatToken,
          label: l10n.einvoiceUatToken,
          obscureText: true,
          helper: status.secretsSet.contains('auth_value_uat')
                ? (l10n.einvoiceConfigTokenSet)
                : null,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-endpoint-dev'),
          controller: _devEndpoint,
          label: l10n.einvoiceDevEndpoint,
          keyboardType: TextInputType.url,
          help: HelpDot(
              l10n.helpTopicEinvoice,
              anchor: HelpAnchor.einvoiceDev,
            ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          key: const ValueKey('einvoice-token-dev'),
          controller: _devToken,
          label: l10n.einvoiceDevToken,
          obscureText: true,
          helper: status.secretsSet.contains('auth_value_dev')
                ? (l10n.einvoiceConfigTokenSet)
                : null,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final statusAsync = ref.watch(eInvoiceStatusProvider);
    final status = statusAsync.value;
    if (status != null) _loadOnce(status);

    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      refreshOn: _changes,
      child: Scaffold(
      appBar: pageBar(context,
        title: l10n.einvoiceConfigTitle,
      ),
      // An unreachable probe used to leave the screen spinning for ever
      // (field report): a failing RPC is now something the owner can see
      // and retry, not a blank page.
      body: switch (statusAsync) {
        AsyncError(:final error) => FormScroll(
            padding: AppSpacing.gutterAll,
            children: [
              ReadFailureBanner(
                key: const ValueKey('einvoice-config-error'),
                error: error,
                retryKey: const ValueKey('einvoice-config-retry'),
                onRetry: () => ref.invalidate(eInvoiceStatusProvider),
              ),
            ],
          ),
        _ when status == null => const LoadingView(),
        _ => FormScroll(
              padding: AppSpacing.gutterAll,
              children: [
                Text(
                  l10n.einvoiceConfigIntro,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                // The connector the country's transmission needs, read against what is stored (not what is being
                // typed): "needs setup" turns to its evidence only once a save reached the server.
                if (ref.watch(currentWorkspaceProvider).value?.countryCode case final country?) ...[
                  const SizedBox(height: AppSpacing.md),
                  CountryCoverageNotices(
                    country: country,
                    operations: const [CoverageOperation.einvoiceTransmission],
                    evidence: CoverageEvidence(
                      channelConfigured: transmissionConnectorConfigured(
                        country,
                        configured: status.configured,
                        provider: status.provider,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                EInvoiceProviderSection(
                  key: const ValueKey('einvoice-provider-section'),
                  form: _providerForm,
                  secretsSet: status.secretsSet,
                  onChanged: (_) => setState(() {}),
                ),
                if (_providerForm.provider == EInvoiceProvider.generic)
                  ..._genericFields(l10n, status),
                // #568 — the customer's own delivery service, beside the
                // government platform above. Behind its feature flag.
                if (ref
                    .watch(enabledFeaturesSyncProvider)
                    .contains(WorkspaceFeature.einvoiceCustomerDelivery))
                  ..._customerFields(l10n, status),
                if (_providerForm.showsTestFields) ..._testEnvFields(l10n, status),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  key: const ValueKey('einvoice-save'),
                  onPressed: _saving ? null : _save,
                  child: Text(l10n.commonSave),
                ),
                if (status.configured) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const ValueKey('einvoice-clear'),
                    onPressed: _saving ? null : _clear,
                    child: Text(
                      l10n.einvoiceConfigClear,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
                ?_receivingPart(status),
                // #2358 — the supplier invoices that reached the space.
                if (ref
                        .watch(enabledFeaturesSyncProvider)
                        .contains(WorkspaceFeature.einvoiceCustomerDelivery) &&
                    ref.watch(currentWorkspaceProvider).value != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  EInvoiceInboxSection(
                    workspaceId: ref.watch(currentWorkspaceProvider).value!.id,
                  ),
                ],
              ],
            ),
      },
      ),
    );
  }
}
