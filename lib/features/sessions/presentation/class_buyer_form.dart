// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who the invoice of a class pass names, asked of a person who is no member of the business before the place is held:
// the one identity form, filled in with what the server knows of them. What the invoice still needs is said under the
// form, and nothing is bought until it is complete.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../profile/domain/personal_info.dart';
import '../../profile/presentation/widgets/personal_info_form.dart';
import '../domain/class_purchase.dart';
import '../domain/session_booking_refusal.dart' show ClassBuyerField;
import 'session_refusal_words.dart' show classBuyerMissingText;

/// Asks the person to confirm [initial] as the buyer; null when they close it without confirming.
Future<PersonalInfo?> askClassBuyer(BuildContext context, PersonalInfo initial) => showTask<PersonalInfo>(
  context,
  size: TaskSize.standard,
  builder: (_) => _ClassBuyerForm(initial: initial),
);

class _ClassBuyerForm extends StatefulWidget {
  const _ClassBuyerForm({required this.initial});

  final PersonalInfo initial;

  @override
  State<_ClassBuyerForm> createState() => _ClassBuyerFormState();
}

class _ClassBuyerFormState extends State<_ClassBuyerForm> {
  /// What the last confirmation left out.
  List<ClassBuyerField> missing = const [];

  /// Closes with [info] once the invoice can name it, and says what it still needs otherwise.
  Future<void> confirm(PersonalInfo info) async {
    final left = classBuyerMissing(info);
    if (left.isNotEmpty) {
      setState(() => missing = left);
      return;
    }
    // confirmed, so closing asks no question about unsaved changes
    TaskSession.maybeOf(context)?.completed();
    Navigator.of(context).pop(info);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Material(
      child: SafeArea(
        child: SingleChildScrollView(
          key: const ValueKey('class-buyer'),
          padding: AppSpacing.gutterAll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const CloseButton(key: ValueKey('class-buyer-close')),
                Expanded(child: Text(l.classBuyDetailsTitle, style: theme.textTheme.titleLarge)),
              ]),
              const SizedBox(height: AppSpacing.sm),
              PersonalInfoForm(
                initial: widget.initial,
                intro: l.classBuyDetailsIntro,
                saveLabel: l.classBuyConfirm,
                layout: PersonalInfoLayout.paired,
                onSave: confirm,
                extraSection: missing.isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.lg),
                        // read out when it appears: the button that caused it is below the fields it names
                        child: Semantics(
                          liveRegion: true,
                          child: Text(classBuyerMissingText(l, missing), key: const ValueKey('class-buyer-missing'),
                              style: TextStyle(color: theme.colorScheme.error)),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
