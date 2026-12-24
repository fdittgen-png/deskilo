// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer a new quote, order or invoice starts with when its address names one.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/billing_customer.dart';
import 'document_buyer.dart';

/// Draws nothing. Once the customers are read it hands [customerId] on, a single time, if the document's own customer
/// field would offer them; somebody unknown, archived or not billable is passed over without a word.
class StartCustomer extends ConsumerStatefulWidget {
  const StartCustomer({
    super.key,
    required this.workspaceId,
    required this.customerId,
    required this.isFree,
    required this.onChoose,
  });

  final String workspaceId;

  /// Whom the address names; null when it names nobody.
  final String? customerId;

  /// Whether the document is still for nobody: what a person chose meanwhile is never replaced.
  final bool Function() isFree;

  /// Makes the document out to the customer, as a choice by hand does.
  final ValueChanged<String> onChoose;

  @override
  ConsumerState<StartCustomer> createState() => _StartCustomerState();
}

class _StartCustomerState extends ConsumerState<StartCustomer> {
  /// Whom the address named, until they were handed on.
  late String? _asked = widget.customerId;

  @override
  Widget build(BuildContext context) {
    if (_asked case final asked? when _offers(asked)) {
      _asked = null;
      // after this frame: the form around it is being built
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isFree()) widget.onChoose(asked);
      });
    }
    return const SizedBox.shrink();
  }

  /// Whether the customer field offers [customerId]; not before the customers and the members were read.
  bool _offers(String customerId) {
    final read = documentParties(ref, widget.workspaceId);
    final members = ref.watch(workspaceMembersProvider);
    // #4414 kept: the customer field below says a failed read, here nobody is chosen
    if (!read.hasValue || (members.isLoading && !members.hasValue)) return false;
    final List<BillingParty> parties = read.requireValue;
    final people = documentCustomers(ref, parties, null);
    return [...people.customers, ...people.members].any((c) => c.id == customerId);
  }
}
