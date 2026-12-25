// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's first step: the workspace's name, and "use the suggested settings" that goes straight to
// the confirmation. #4746 -- apart from the onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/form_kit.dart';

class OnboardingNameStep extends StatelessWidget {
  const OnboardingNameStep({
    super.key,
    required this.header,
    required this.name,
    required this.onEdited,
    required this.onUseSuggested,
  });

  /// The Create / Join switch, or the host the space is created on.
  final Widget header;

  /// The name's controller and the focus the wizard moves to it.
  final ({TextEditingController controller, FocusNode focus}) name;
  final VoidCallback onEdited;

  /// Null while busy or while the name is not valid.
  final VoidCallback? onUseSuggested;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: AppSpacing.xl),
        AppTextField(
          key: const ValueKey('onboarding-name'),
          controller: name.controller,
          focusNode: name.focus,
          autofocus: true,
          label: l10n.workspaceNameLabel,
          onChanged: (_) => onEdited(),
          validator: (v) => (v == null || v.trim().isEmpty) ? (l10n.taxRefRequired) : null,
        ),
        const SizedBox(height: AppSpacing.md),
        TextButton.icon(
          key: const ValueKey('onboarding-use-suggested'),
          onPressed: onUseSuggested,
          icon: const Icon(Icons.fast_forward_outlined),
          label: Text(l10n.onboardingUseSuggested),
        ),
      ],
    );
  }
}
