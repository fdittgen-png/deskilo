// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › My data: the person's own records, one view at a time — finances,
// reservations and visits, personal information. The view is the route's
// (`/me/data?view=`), so a link, Back and a reload all land on the same one.
// #2557 C2 — each view reads its own source and keeps its own state: the
// finances per workspace host (the own-finances screen), the reservations
// on every host the account names (#2553's body, the guest visits inside
// it), and the personal information with the personal part of my
// data read on my personal home (`export_my_personal_data_v1`). A source
// that fails says so with Try again in its own view; the others stay.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../profile/presentation/screens/settings_screen.dart';
import 'me_shell.dart';
import 'personal_data_card.dart';
import 'workspace_exports_card.dart';

/// The `view` query of My data; finances when absent or unknown.
enum MeDataView {
  finances('finances'),
  reservations('reservations'),
  profile('profile');

  const MeDataView(this.wire);

  final String wire;

  static MeDataView fromQuery(String? wire) =>
      values.where((v) => v.wire == wire).firstOrNull ?? finances;

  String label(AppLocalizations l10n) => switch (this) {
        finances => l10n.tabMoney,
        reservations => l10n.meDataViewReservations,
        profile => l10n.personalInfoTitle,
      };
}

/// The address of My data on [view], narrowed to [workspaceId] when given.
String meDataRoute({
  MeDataView view = MeDataView.finances,
  String? workspaceId,
}) =>
    Uri(path: MeTab.data.path, queryParameters: {
      'view': view.wire,
      if (workspaceId != null && workspaceId.isNotEmpty) 'workspace': workspaceId,
    }).toString();

class MeDataTab extends StatelessWidget {
  const MeDataTab({
    super.key,
    required this.view,
    required this.finances,
    required this.reservations,
    this.workspaceId,
  });

  final MeDataView view;

  /// The person's own finances and reservations, each a page of its own that is given the name and the choice the views share.
  /// The route hands them in, so the hub owes those features nothing.
  final Widget Function(MeViewOf viewOf) finances;
  final Widget Function(MeViewOf viewOf) reservations;

  /// Narrows the finances to one space, as a space's own screens link.
  final String? workspaceId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final MeViewOf viewOf = (
      title: l10n.meTabData,
      choice: MeChoice<MeDataView>(
        key: const ValueKey('me-data-views'),
        views: [
          for (final v in MeDataView.values) (value: v, label: v.label(l10n), key: ValueKey('me-data-view-${v.wire}')),
        ],
        chosen: view,
        onChosen: (to) => context.go(meDataRoute(view: to, workspaceId: workspaceId)),
      ),
    );
    return switch (view) {
      MeDataView.finances => finances(viewOf),
      MeDataView.reservations => KeyedSubtree(
        key: const ValueKey('me-data-reservations'),
        child: reservations(viewOf),
      ),
      MeDataView.profile => _Personal(viewOf: viewOf),
    };
  }
}

/// What the person's account says of them, and a file of what is held about them: by their own account, then by each
/// business. At the desk the files stand beside the rest, on the white of the calendar's panels.
class _Personal extends ConsumerWidget {
  const _Personal({required this.viewOf});

  final MeViewOf viewOf;

  static const _files = [PersonalDataCard(), WorkspaceExportsCard()];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final about = [
      ...accountSettingsTiles(context, ref, only: AccountTileGroup.profile),
      ...accountSettingsTiles(context, ref, only: AccountTileGroup.identity),
    ];
    Widget list(List<Widget> children) => ListView(
      key: const ValueKey('me-data-profile'),
      padding: const EdgeInsets.only(bottom: MeSpace.s8),
      children: children,
    );
    return MePage(
      title: viewOf.title,
      narrowing: [MeNarrowing(choice: viewOf.choice, apart: true)],
      child: LayoutBuilder(
        builder: (context, room) {
          if (!WindowClass.ofWidth(room.maxWidth).atLeast(WindowClass.expanded)) return list([...about, ..._files]);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: list(about)),
              const Expanded(
                flex: 2,
                child: MePanel(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(vertical: MeSpace.s2),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _files),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
