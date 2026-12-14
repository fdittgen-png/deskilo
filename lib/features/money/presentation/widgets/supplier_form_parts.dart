// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4608 -- what the supplier form is drawn with: its frame (the title, the fields in a scroll, Cancel and
// Save under them), the verdict of a registry lookup above the fields, and the postal code beside the city.
// The form itself, its fields and its save step are in supplier_dialogs.dart.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_submit_keys.dart';
import '../../domain/company_lookup.dart';
import '../../domain/supplier_prefill.dart';
import 'supplier_lookup_dialog.dart';

abstract final class _SupplierFormMetrics {
  // In a narrower form the two follow each other.
  // content-fit: a postal code and a city on one line, each wide enough for its label and a value
  static const double pairMinWidth = 400;

  /// The postal code is the shorter of the two.
  static const int postalFlex = 2;
  static const int cityFlex = 3;
}

/// The supplier form in its task: [title], then [children] in a scroll, and Cancel and Save under them,
/// in view whatever the length of the form. Save and the keyboard's submit run [onSubmit]; neither answers
/// while [busy]. Cancel leaves through the task, which asks before typed work is left.
class SupplierFormFrame extends StatelessWidget {
  const SupplierFormFrame({
    super.key,
    required this.title,
    required this.children,
    required this.busy,
    required this.onSubmit,
  });

  final String title;
  final List<Widget> children;
  final bool busy;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The keyboard when it is up, otherwise the system navigation bar.
    final bottom = media.viewInsets.bottom > 0 ? media.viewInsets.bottom : media.viewPadding.bottom;
    return FormSubmitKeys(
      onSubmit: onSubmit,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xl,
                  top: AppSpacing.xl,
                  right: AppSpacing.xl,
                  bottom: AppSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const FormGap(),
                    ...children,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.xl,
                right: AppSpacing.xl,
                bottom: AppSpacing.lg,
              ),
              // Side by side while they fit; stacked when they do not.
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                overflowSpacing: AppSpacing.sm,
                overflowAlignment: OverflowBarAlignment.end,
                overflowDirection: VerticalDirection.up,
                children: [
                  TextButton(
                    key: const ValueKey('supplier-cancel'),
                    onPressed: busy ? null : () => Navigator.of(context).maybePop(),
                    child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                  ),
                  FilledButton(
                    key: const ValueKey('supplier-save'),
                    onPressed: busy ? null : onSubmit,
                    child: Text(MaterialLocalizations.of(context).saveButtonLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The verdict of the registry lookup the form was filled by, its source and its time, read as one
/// announcement.
class SupplierReviewHeader extends StatelessWidget {
  const SupplierReviewHeader({super.key, required this.prefill});

  final SupplierPrefill prefill;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final result = prefill.result;
    final at = result.lookedUpAt;
    final provider = supplierLookupProviderName(l10n, result.providerId);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            key: const ValueKey('supplier-review-status'),
            supplierLookupStatusText(l10n, result),
            style: theme.textTheme.titleSmall,
          ),
          if (at != null)
            Text(
              key: const ValueKey('supplier-review-source'),
              l10n.supplierLookupSource(
                provider,
                appFormatOf(context).dateTime(at),
              ),
              style: theme.textTheme.bodySmall,
            ),
          Text(
            result.retrieval == LookupRetrieval.notReturned
                ? l10n.supplierLookupNothingReturned
                : l10n.supplierLookupReviewHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const FormGap(),
        ],
      ),
    );
  
  }
}

/// The [postal] code and the [city]: on one line where the form is wide enough for both, one under the
/// other where it is not. One tree for both, so a field keeps its focus when the window is resized.
class SupplierPostalAndCity extends StatelessWidget {
  const SupplierPostalAndCity({super.key, required this.postal, required this.city});

  final Widget postal;
  final Widget city;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final paired = box.maxWidth >= _SupplierFormMetrics.pairMinWidth;
      return Flex(
        direction: paired ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: paired ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            flex: paired ? _SupplierFormMetrics.postalFlex : 0,
            fit: paired ? FlexFit.tight : FlexFit.loose,
            child: postal,
          ),
          if (paired) const SizedBox(width: AppSpacing.md),
          Flexible(
            flex: paired ? _SupplierFormMetrics.cityFlex : 0,
            fit: paired ? FlexFit.tight : FlexFit.loose,
            child: city,
          ),
        ],
      );
    },
  );
}
