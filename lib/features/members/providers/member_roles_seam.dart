// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The section "Roles here" on the page of a member: it shows roles that other features keep, so the app gives it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Draws the roles of the member of a business.
typedef _MemberRolesBuilder = Widget Function(String workspaceId, String memberId);

/// The section as the app gives it; null where none does, and the page then has none.
final memberRolesSectionProvider = Provider<_MemberRolesBuilder?>((ref) => null, name: 'memberRolesSectionProvider');
