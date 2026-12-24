// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../providers/directory_providers.dart';

/// The switch "employed", for a business that keeps no terms of employment.
class MemberEmploymentTile extends ConsumerWidget {
  const MemberEmploymentTile({
    super.key,
    required this.member,
    required this.editable,
  });
  final String member;
  final bool editable;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final value = ref.watch(employmentStatusProvider(member));
    if (value.hasError) {
      return ReadFailureBanner(
        error: value.error!,
        retryKey: const ValueKey('member-employment-tile-retry'),
        onRetry: () => ref.invalidate(employmentStatusProvider(member)),
      );
    }
    return SwitchListTile(
      key: const ValueKey('member-employment-tile-portal-employed'),
      value: value.value ?? false,
      title: Text(l.portalEmployed),
      subtitle: Text(
        l.portalEmploymentHint,
      ),
      onChanged: editable && value.hasValue
          ? (employed) async {
              // the employment has dates or an amount: the switch says where it is changed instead of a failure
              var hasTerms = false;
              final ok = await runGuarded(
                context,
                domain: 'members',
                message: 'save member employment failed',
                errorText:
                    l.portalActionFailed,
                action: () async {
                  try {
                    await ref.read(accountContactActionsProvider()).employment(member, employed: employed);
                  } on Object catch (e) {
                    if (appFailureFrom(e) case Refusal(code: DkCode.dko01, details: 'employment_page')) {
                      hasTerms = true;
                    } else {
                      rethrow;
                    }
                  }
                },
              );
              if (hasTerms && context.mounted) AppSnack.error(context, l.employmentRefusedSwitch);
              if (ok && context.mounted) {
                ref.invalidate(employmentStatusProvider(member));
              }
            }
          : null,
    );
  }
}
