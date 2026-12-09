// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The admin actions on ONE member (#825) — subscription, overage policy,
// limits, roles, co-ownership, kiosk, pause, join decisions, badges, the
// agreement, the home site — as top-level functions, so the member page and
// the Members & plans screen run the SAME code with the same guards, dialogs
// and invalidations. Each takes the screen's context and ref; each is a no-op
// when the pick is cancelled or unchanged. One file per concern under
// member_admin/; every write runs through runMemberCommand.
export 'member_admin/member_home_site_actions.dart';
export 'member_admin/member_join_actions.dart';
export 'member_admin/member_limit_actions.dart';
export 'member_admin/member_role_actions.dart';
export 'member_admin/member_terms_actions.dart';
export 'member_subscription_action.dart';
export 'subscription_text.dart';
