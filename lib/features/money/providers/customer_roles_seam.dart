// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The section "Roles here" on the record of a customer: it shows roles that other features keep, so the app gives it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/billing_customer.dart';

/// Draws the roles of the customer of a business; the callback opens the form of the record, null for who only reads it.
typedef _CustomerRolesBuilder = Widget Function(String workspaceId, BillingParty customer, VoidCallback? onEdit);

/// The section as the app gives it; null where none does, and the record then has none.
final customerRolesSectionProvider = Provider<_CustomerRolesBuilder?>((ref) => null, name: 'customerRolesSectionProvider');
