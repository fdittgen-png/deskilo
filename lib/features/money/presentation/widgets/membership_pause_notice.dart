// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place in a member's finances where their pause is said. The app fills it: the pause is a matter of the membership.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What says that the member of an id is paused; nothing where the app wires none.
final membershipPauseNoticeProvider = Provider<Widget Function(String? memberId)?>(
  (ref) => null,
  name: 'membershipPauseNoticeProvider',
);

/// The notice in the finances of [memberId].
class MembershipPausePlace extends ConsumerWidget {
  const MembershipPausePlace({super.key, required this.memberId});

  /// Whose finances the page shows.
  final String? memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(membershipPauseNoticeProvider)?.call(memberId) ?? const SizedBox.shrink();
}
