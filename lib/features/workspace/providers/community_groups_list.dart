// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place in the settings of the community where the list of the WhatsApp groups stands. The list belongs to the members; the app puts it here.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Builds the list for [workspaceId], with [help] beside its heading; [afterChange] is told after each change of a group.
typedef CommunityGroupsList = Widget Function({required String workspaceId, required Widget help, required VoidCallback afterChange});

/// The list of the WhatsApp groups, given by the app.
final communityGroupsListProvider = Provider<CommunityGroupsList>(
  (ref) => throw UnimplementedError('the list of the WhatsApp groups is wired by the app'),
  name: 'communityGroupsListProvider',
);
