// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup guide says under its step Approvals, from the rules the page of that step reads.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../providers/event_providers.dart';

/// For how many kinds of request a rule asks for an approval, or that none does; null while the rules are read, when
/// they cannot be read, and for a default rule alone, which counts no kinds.
String? setupApprovalsValue(BuildContext context, WidgetRef ref) => switch (ref.watch(validationPoliciesProvider)) {
  AsyncData(value: []) => context.l10n.setupValueNoApprovals,
  AsyncData(:final value) => switch ({for (final rule in value) ?rule.eventType}.length) {
    0 => null,
    final kinds => context.l10n.setupValueApprovals(kinds),
  },
  _ => null,
};
