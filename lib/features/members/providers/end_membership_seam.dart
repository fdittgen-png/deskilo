// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task that ends a membership: it asks about the customer the person may stay, which is money's, so the app gives it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the task for the member [memberId] of [workspaceId], shown as [name].
typedef EndMembershipOpener =
    Future<void> Function(
      BuildContext context, {
      required String workspaceId,
      required String memberId,
      required String name,
    });

/// The task as the app gives it; null where none does, and the page then has no row for it.
final endMembershipOpenerProvider = Provider<EndMembershipOpener?>((ref) => null, name: 'endMembershipOpenerProvider');
