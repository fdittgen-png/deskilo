// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "e-invoicing": the platform as the server stores it (the
// connector, whether it can send, which test environments are ready) and,
// while none is saved, the connector's documented test addresses
// (`EInvoiceProvider.sandbox`). The credentials themselves are typed on the
// e-invoicing platform screen, one tap away: they are secrets the server
// never returns, and that screen is their one editor. Where the country
// routes every invoice through its national channel, the guide sends the
// sandbox test document (#3883, `EInvoiceTestCard`) and says what is still
// missing (`NationalChannelStatus`): live issuing opens with the production
// authorisation the installation's operator records. Beside it, what the
// law asks in the space's country: the dated duties of the tax reference
// data (`mandatesFor`), an unconfirmed date said to be unconfirmed, and a
// country the server refuses to issue for said to be refused.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/einvoice_gateway.dart';
import '../../domain/einvoice_mandates.dart';
import '../../providers/money_providers.dart';
import '../invoice_actions.dart' show watchWorkspaceTaxReference;
import 'e_invoice_sheet.dart';
import 'einvoice_provider_section.dart';
import 'einvoice_test_card.dart';
import 'national_channel_status.dart';
import 'receiving_duty_line.dart';

class SetupEInvoicingStep extends ConsumerWidget {
  const SetupEInvoicingStep({super.key, required this.countryCode});

  /// The space's country, whose obligations the preview states.
  final String countryCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(eInvoiceStatusProvider)) {
        AsyncValue(hasValue: true, :final value) => SetupStepLayout(
          form: _PlatformForm(
            countryCode: countryCode,
            status: value ?? const EInvoiceProviderStatus(configured: false),
            gateway:
                ref.watch(eInvoiceGatewayProvider).value ??
                EInvoiceGatewayConfig.notConfigured,
          ),
          previewTitle: context.l10n.setupGuidanceTitle,
          preview: _Obligations(countryCode: countryCode),
        ),
        AsyncError(:final error) => Padding(
          padding: AppSpacing.lgAll,
          child: ReadFailureBanner(
            key: const ValueKey('setup-einvoicing-failed'),
            error: error,
            onRetry: () => ref.invalidate(eInvoiceStatusProvider),
          ),
        ),
        _ => const LoadingView(),
      };
}

class _PlatformForm extends StatelessWidget {
  const _PlatformForm({required this.countryCode, required this.status, required this.gateway});

  /// The country of the business, which may ask for a platform.
  final String countryCode;

  final EInvoiceProviderStatus status;
  final EInvoiceGatewayConfig gateway;

  String _platform(BuildContext context) {
    final l10n = context.l10n;
    if (!status.configured) return l10n.setupGrowEinvoicingNone;
    final name = eInvoiceProviderName(l10n, status.provider);
    return gateway.configured
        ? l10n.setupGrowEinvoicingReady(name)
        : l10n.setupGrowEinvoicingIncomplete(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.setupStepHint('einvoicing')),
        const FormGap.large(),
        Text(
          _platform(context),
          key: const ValueKey('setup-einvoicing-platform'),
          style: theme.textTheme.titleSmall,
        ),
        ReceivingDutyLine(countryCode: countryCode, padding: const EdgeInsets.only(top: AppSpacing.sm)),
        const FormGap(),
        Semantics(
          header: true,
          child: Text(
            l10n.setupGrowEinvoicingTestTitle,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const FormGap.small(),
        _TestEnvironments(provider: status.provider, gateway: gateway),
        const FormGap(),
        InlineBanner(
          key: const ValueKey('setup-einvoicing-test-send'),
          icon: Icons.science_outlined,
          severity: InlineBannerSeverity.info,
          text: l10n.setupGrowEinvoicingTestSend,
        ),
        const FormGap.small(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('setup-einvoicing-open'),
            onPressed: () => context.push(Routes.einvoiceConfig),
            child: Text(l10n.setupGrowEinvoicingOpen),
          ),
        ),
      ],
    );
  }
}

/// The test environments that are ready, or the connector's documented
/// test addresses while none is.
class _TestEnvironments extends StatelessWidget {
  const _TestEnvironments({required this.provider, required this.gateway});

  final EInvoiceProvider provider;
  final EInvoiceGatewayConfig gateway;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ready = gateway.testEnvironments;
    if (ready.isNotEmpty) {
      return Text(
        l10n.setupGrowEinvoicingTestReady(
          ready
              .map(
                (e) => EInvoiceEnvironment.fromWire(e) == EInvoiceEnvironment.dev ? l10n.einvoiceEnvDev : l10n.einvoiceEnvUat,
              )
              .join(', '),
        ),
        key: const ValueKey('setup-einvoicing-test-ready'),
      );
    }
    final sandbox = provider.sandbox;
    if (sandbox.isEmpty) {
      return Text(
        l10n.setupGrowEinvoicingNoSandbox,
        key: const ValueKey('setup-einvoicing-no-sandbox'),
      );
    }
    return Column(
      key: const ValueKey('setup-einvoicing-sandbox'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.setupGrowEinvoicingSandboxIntro),
        for (final MapEntry(:key, :value) in sandbox.entries)
          ListTile(
            key: ValueKey('setup-einvoicing-sandbox-${key.wire}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(eInvoiceFieldLabel(l10n, key)),
            subtitle: SelectableText(value),
          ),
      ],
    );
  }
}

/// The country's dated e-invoicing duties, as the tax reference data has
/// them.
class _Obligations extends ConsumerWidget {
  const _Obligations({required this.countryCode});

  final String countryCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final today = ref.watch(clockProvider).now();
    final dates = appFormatOf(context).dates(DateShape.date);
    final duties = mandatesFor(countryCode);
    // Until the workspace's own tax reference is ready nothing is refused.
    final reference = watchWorkspaceTaxReference(ref);
    final refused =
        reference != null &&
        nationalChannelRequiredOn(reference).contains(
          countryCode.trim().toUpperCase(),
        );
    return Column(
      key: const ValueKey('setup-einvoicing-preview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.setupGrowEinvoicingLawTitle,
          style: theme.textTheme.titleSmall,
        ),
        const FormGap.small(),
        if (duties.isEmpty)
          Text(
            l10n.setupGrowEinvoicingNoMandate,
            key: const ValueKey('setup-einvoicing-no-mandate'),
          ),
        for (final (index, duty) in duties.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              mandateText(l10n, duty, today, dates),
              key: ValueKey('setup-einvoicing-duty-$index'),
            ),
          ),
        if (duties.any((d) => !d.confirmed)) ...[
          const FormGap.small(),
          Text(
            l10n.setupGrowEinvoicingUnconfirmed,
            key: const ValueKey('setup-einvoicing-unconfirmed'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (refused) ...[
          const FormGap(),
          InlineBanner(
            key: const ValueKey('setup-einvoicing-refused'),
            icon: Icons.block,
            text: l10n.setupGrowEinvoicingChannel,
          ),
          const FormGap(),
          const NationalChannelStatus(),
          const EInvoiceTestCard(),
        ],
      ],
    );
  }
}
