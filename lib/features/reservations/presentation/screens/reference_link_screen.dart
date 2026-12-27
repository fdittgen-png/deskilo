// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../domain/space_code.dart';
import '../widgets/reference_open.dart';

/// Deep-link targets `/res/:id` and `/space/:kind/:id` (0106): the
/// reference links inside a WhatsApp-mirrored message land here — the
/// app opens straight onto the reservation's detail sheet or the
/// space's booking sheet, exactly like tapping the link in-app. When
/// the sheet closes (or the target is gone, which the openers report
/// with their usual snacks), the Reserve hub takes over.
class ReferenceLinkScreen extends ConsumerStatefulWidget {
  const ReferenceLinkScreen.reservation({super.key, required this.id})
      : kind = null;

  const ReferenceLinkScreen.space({
    super.key,
    required SpaceKind this.kind,
    required this.id,
  });

  /// null = a reservation link; else the space kind.
  final SpaceKind? kind;
  final String id;

  @override
  ConsumerState<ReferenceLinkScreen> createState() =>
      _ReferenceLinkScreenState();
}

class _ReferenceLinkScreenState extends ConsumerState<ReferenceLinkScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final address = GoRouter.of(context).routeInformationProvider;
    final here = address.value.uri;
    final kind = widget.kind;
    if (kind == null) {
      await openReservationById(context, ref, widget.id);
    } else {
      await openSpaceById(context, ref, kind: kind, id: widget.id);
    }
    // the sheet may have led somewhere else, to the calendar of the place: that stands
    if (!mounted || address.value.uri != here) return;
    context.go(Routes.reserve);
  }

  @override
  // A still, empty host — the sheet opens over it in the same frame; a
  // spinner here would animate under the sheet for its whole life.
  // #4618 -- under the sheet, a way back, for whoever closes the sheet before it leaves
  Widget build(BuildContext context) => Scaffold(
    appBar: untitledPageBar(
      context,
      leading: const PageBackButton(key: ValueKey('page-back')),
    ),
    body: const SizedBox.shrink(),
  );
}
