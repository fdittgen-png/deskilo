// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/i18n/time_zone_picker.dart';
import '../../../../core/i18n/time_zones.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/currency_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../application/creation_intent.dart';
import '../../application/start_workspace.dart';
import '../../domain/template_outline.dart';
import '../../domain/template_preview.dart';
import 'template_group_label.dart';

/// #1636 — what a creation makes, as one explicit choice. One test
/// workspace is the default: the pair used to be pre-ticked, and an
/// owner who only wanted to look around left with a production twin.
class CreationShapeSelector extends StatelessWidget {
  const CreationShapeSelector({
    super.key,
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final CreationShape value;
  final ValueChanged<CreationShape> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    RadioListTile<CreationShape> tile(
            CreationShape shape, String title, String hint) =>
        RadioListTile<CreationShape>(
          key: ValueKey('onboarding-shape-${shape.name}'),
          value: shape,
          enabled: enabled,
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(hint),
        );
    return Column(
      key: const ValueKey('onboarding-shape'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.onboardingShapeLabel,
            style: Theme.of(context).textTheme.titleSmall),
        RadioGroup<CreationShape>(
          key: const ValueKey('onboarding-creation-shape-test'),
          groupValue: value,
          onChanged: (shape) {
            if (enabled && shape != null) onChanged(shape);
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            tile(
              CreationShape.test,
              l10n.onboardingShapeTest,
              l10n.onboardingShapeTestHint,
            ),
            tile(
              CreationShape.real,
              l10n.onboardingShapeReal,
              l10n.onboardingShapeRealHint,
            ),
            tile(
              CreationShape.pair,
              l10n.onboardingShapePair,
              l10n.onboardingWithTwinHint,
            ),
          ]),
        ),
      ],
    );
  }
}

/// The facts Create commits to: what it makes, on which server, and
/// whether it bills for real. One workspace is one row; a pair says first
/// how many there are.
class CreationSummary extends ConsumerWidget {
  const CreationSummary({super.key, required this.shape});

  final CreationShape shape;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // the usual server says nothing; one the person chose is named
    final backend = ref.watch(activeBackendProvider).value;
    final host = backend == null || ActiveBackend.isDefault(backend) ? null : backend.host;
    final billing = shape.realBilling
        ? l10n.onboardingSummaryBillingOn
        : l10n.onboardingSummaryBillingOff;
    final single = switch (shape) {
      CreationShape.test => l10n.onboardingShapeTest,
      CreationShape.real => l10n.onboardingShapeReal,
      CreationShape.pair => null,
    };
    return Column(
      key: const ValueKey('onboarding-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (single == null)
          ListTile(
            key: const ValueKey('onboarding-summary-count'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.copy_all_outlined),
            title: Text(l10n.onboardingSummaryCount(shape.workspaceCount)),
            subtitle: Text(l10n.onboardingShapePair),
          ),
        ListTile(
          key: const ValueKey('onboarding-summary-billing'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(shape.realBilling
              ? Icons.receipt_long_outlined
              : Icons.science_outlined),
          title: Text(single ?? billing),
          subtitle: single == null ? null : Text(billing),
        ),
        if (host != null)
          ListTile(
            key: const ValueKey('onboarding-summary-server'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.dns_outlined),
            title: Text(l10n.onboardingSummaryServer(host)),
          ),
      ],
    );
  }
}

/// #1636 — a sent creation whose answer never arrived. Its payload is
/// frozen: the only way forward is to ask the server about the SAME
/// request, which either returns the workspace it made or makes it now.
class CreationPendingBanner extends StatelessWidget {
  const CreationPendingBanner({
    super.key,
    required this.changed,
    required this.onRetryAsSent,
  });

  /// The form no longer matches what was sent.
  final bool changed;
  final VoidCallback onRetryAsSent;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return InlineBanner(
      key: const ValueKey('onboarding-intent-pending'),
      icon: Icons.sync_problem_outlined,
      severity: InlineBannerSeverity.info,
      text: changed
          ? (l10n.onboardingIntentChanged)
          : (l10n.onboardingIntentResumed),
      actionLabel: l10n.onboardingRetryAsSent,
      // The banner asserts label and action come together; a press while
      // busy is ignored by the wizard's own single-flight guard.
      onAction: onRetryAsSent,
    );
  }
}

/// What the chosen template sets up, or why this server refuses it.
class TemplateOutlineView extends StatelessWidget {
  const TemplateOutlineView({super.key, required this.outline});

  final TemplateOutline? outline;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final outline = this.outline;
    if (outline == null) return const SizedBox.shrink();
    if (outline.refused) {
      return InlineBanner(
        key: const ValueKey('onboarding-template-refused'),
        icon: Icons.block,
        text: [
          l10n.libraryNotSupported,
          ?outline.reason,
        ].join(' '),
      );
    }
    final groups =
        outline.groups.map((g) => templateGroupLabel(l10n, g)).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outline.compatibility == TemplateCompatibility.partial)
          InlineBanner(
            key: const ValueKey('onboarding-template-partial'),
            icon: Icons.info_outline,
            severity: InlineBannerSeverity.info,
            text: l10n.libraryPartial,
          ),
        if (groups.isNotEmpty)
          Text(
            l10n.onboardingTemplateSetsUp(groups),
            key: const ValueKey('onboarding-confirm-groups'),
          ),
      ],
    );
  }
}

/// #1636 — currency and time zone, each checked against what the app can
/// actually use rather than "three letters" and "not empty".
class PlaceFields extends ConsumerWidget {
  const PlaceFields({
    super.key,
    required this.currency,
    required this.currencyFocus,
    required this.timezone,
    required this.timezoneFocus,
  });

  final TextEditingController currency, timezone;
  final FocusNode currencyFocus, timezoneFocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          FormField<String>(
            initialValue: currency.text,
            validator: (_) => isKnownCurrency(currency.text)
                ? null
                : l10n.onboardingCurrencyUnknown,
            builder: (field) => CurrencyField(
              textKey: const ValueKey('onboarding-currency'),
              controller: currency,
              focusNode: currencyFocus,
              label: l10n.workspaceCurrencyLabel,
              error: field.errorText,
              onChanged: field.didChange,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          // The zone is picked from the IANA database the clock installs from
          // (search by city or zone id), never typed (#3563).
          AppTextField(
            key: const ValueKey('onboarding-timezone'),
            controller: timezone,
            label: l10n.workspaceTimezoneLabel,
            focusNode: timezoneFocus,
            readOnly: true, // field-locked: the zone is picked from the list, never typed
            onTap: () async {
              final picked = await showTimeZonePicker(
                context,
                current: timezone.text,
                now: ref.read(clockProvider).now(),
              );
              if (picked != null) timezone.text = picked;
            },
            action: const Icon(Icons.search),
            validator: (v) => TimeZones.isKnown(v?.trim() ?? '')
                ? null
                : (l10n.workspaceTimezoneUnknown),
          ),
          const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

/// #2562 C2c -- where this space will be created: the enrolled host chosen
/// under My spaces, in place of the Create/Join choice of this server.
class OnboardingHostLine extends StatelessWidget {
  const OnboardingHostLine(this.host, {super.key});

  /// The host name.
  final String host;

  @override
  Widget build(BuildContext context) => InlineBanner(
        key: const ValueKey('onboarding-host'),
        icon: Icons.dns_outlined,
        severity: InlineBannerSeverity.info,
        text: context.l10n.createOnHostBanner(host),
      );
}
