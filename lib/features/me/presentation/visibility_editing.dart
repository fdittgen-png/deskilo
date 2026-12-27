// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 / #2558 -- what every "who sees me" editor shares: the checked save of one part's audience, the About me
// editor, the sheet that picks an audience and its chosen places, and the personal home said in words. The workspace
// card (VisibilityCard) and Me's own surface (#4921 S5, MeWhoSeesMe) both use them, so they cannot disagree.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/row_sign.dart';
import '../../../core/ui/server_label.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/workspace_directory_providers.dart';
import '../domain/audience_space.dart';
import '../domain/visibility.dart';
import '../domain/visibility_write.dart';
import '../providers/audience_spaces_provider.dart';
import '../providers/me_providers.dart';
import '../providers/visibility_epoch_provider.dart';
import 'about_sheet.dart';
import 'visibility_labels.dart';

/// The commands of a "who sees me" editor that holds [ref].
class VisibilityEditing {
  const VisibilityEditing(this.ref);

  final WidgetRef ref;

  /// The name of a chosen space, for the widening question: from the home's list once [answered] (the card's own
  /// read came back), else what kind of space it is. #4414 kept: the names wait for a read that answered.
  String Function(String id) spaceNamer(BuildContext context, {required bool answered}) {
    final l10n = context.l10n;
    final listed = answered
        // only names the spaces in the widening question: an unread list says "a place", never "none"
        ? ref.watch(audienceSpacesProvider).value ?? const <AudienceSpace>[]
        : const <AudienceSpace>[];
    return (id) => audienceSpaceLabel(l10n, listed.where((space) => space.id == id).firstOrNull);
  }

  /// Profession and bio, written by set_my_about; the card rereads what it changed.
  Future<void> editAbout(BuildContext context, MyVisibility current) async {
    final l10n = context.l10n;
    final about = await showTask<(String, String)>(
      context,
      size: TaskSize.standard,
      builder: (_) => AboutMeSheet(profession: current.profession, bio: current.bio),
    );
    if (about == null || !context.mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'me',
      message: 'save about failed',
      errorText: l10n.visibilityAboutSaveFailed,
      action: () => ref.read(meActionsProvider).saveAbout(about.$1, about.$2),
    );
    if (ok) ref.invalidate(myVisibilityProvider);
  }

  /// #2558 C2 — the checked write: [read] holds the value the person last
  /// read (or reviewed after a conflict) for [field]. A reply of an older
  /// account or home is ignored; a conflict rereads the card and goes on to
  /// the review.
  Future<void> save(BuildContext context, VisibilityField field,
      MyVisibility read, FieldAudience picked) async {
    try {
      final saved = await ref.read(meActionsProvider).choose(
            field,
            picked,
            saved: read,
            epoch: () =>
                context.mounted ? ref.read(visibilityEpochProvider) : '',
          );
      if (saved != null && context.mounted) {
        ref.invalidate(myVisibilityProvider);
      }
    } on VisibilityConflict {
      if (context.mounted) ref.invalidate(myVisibilityProvider);
      rethrow;
    }
  }
}

/// Picks one audience; "chosen spaces" also picks the spaces.
/// #2558 — the spaces come from the personal home's list; a saved space
/// the list no longer names stays chosen and visible until it is unticked.
class AudienceSheet extends ConsumerStatefulWidget {
  const AudienceSheet({super.key, required this.field, required this.current});

  final VisibilityField field;
  final FieldAudience current;

  @override
  ConsumerState<AudienceSheet> createState() => _AudienceSheetState();
}

class _AudienceSheetState extends ConsumerState<AudienceSheet> {
  late VisibilityAudience _audience = widget.current.audience;
  late final Set<String> _chosen = {...widget.current.workspaces};

  FieldAudience get _choice => FieldAudience(_audience, {..._chosen});

  /// Whether [space] is one of my businesses of test data; which of another installation's are is not known here.
  bool _isTest(AudienceSpace space) =>
      space.hostedHere && ref.watch(myDevelopmentWorkspaceIdsProvider).contains(space.id.split(':').last);

  /// One space: its name, and when it needs it where it lives (a name
  /// another space shares) and whether the home can verify it. A space on
  /// another installation is chosen while its membership fact is in force.
  Widget _space(String id, AudienceSpace? space, {bool ambiguous = false}) {
    final l10n = context.l10n;
    final chosen = _chosen.contains(id);
    final test = space != null && _isTest(space);
    final hue = test
        ? AppEnvironmentColors.developmentOf(Theme.of(context).brightness)
        : MeTokens.of(context).sourceHueOf(id);
    final notes = [
      if (test) l10n.mySpacesTestSpace,
      if (space != null && !space.verified) l10n.visibilitySpaceUnverified,
      if (space != null && ambiguous)
        l10n.visibilitySpaceAmbiguous(audienceSpaceSource(l10n, space)),
    ];
    // A saved space can always be unticked (narrowing needs no
    // verification); only a selectable one added.
    final enabled = space == null ? chosen : space.selectable || chosen;
    return CheckboxListTile(
      key: ValueKey('visibility-space-$id'),
      value: chosen,
      secondary: test
          ? MeFace.sign(Icons.science_outlined, hue: hue)
          : BusinessFace(id: id, name: audienceSpaceLabel(l10n, space), here: space?.hostedHere ?? false),
      title: Text(audienceSpaceLabel(l10n, space)),
      subtitle: notes.isEmpty ? null : Text(notes.join(' · ')),
      enabled: enabled,
      onChanged: enabled
          ? (on) => setState(
              () => on == true ? _chosen.add(id) : _chosen.remove(id))
          : null,
    );
  }

  /// Whether a space of another installation is offered for this part.
  bool get _elsewhere => FieldAudience.crossesInstallations(widget.field);

  List<Widget> _spaces(BuildContext context) {
    final l10n = context.l10n;
    final listed = ref.watch(audienceSpacesProvider);
    if (listed.hasError) {
      return [
        ReadFailureBanner(
          key: const ValueKey('visibility-spaces-unavailable'),
          error: listed.error!,
          onRetry: () => ref.invalidate(audienceSpacesProvider),
        ),
        for (final id in _chosen.toList()..sort()) _space(id, null),
      ];
    }
    final spaces = listed.value;
    if (spaces == null) return const [LoadingView()];
    // Offered: what can be chosen, what is chosen, and the spaces elsewhere
    // the home cannot verify yet; a space of this home I hold no active
    // membership in is not offered.
    final shown = [
      for (final space in spaces)
        if (_chosen.contains(space.id) ||
            space.selectable && (space.hostedHere || _elsewhere) ||
            !space.hostedHere && _elsewhere)
          space,
    ];
    // a business and its side for test data share a name; that word tells them apart
    final (tests, real) = (shown.where(_isTest).toList(), shown.where((space) => !_isTest(space)).toList());
    final ambiguous = {...ambiguousNames(real), ...ambiguousNames(tests)};
    final unlisted = unlistedChoices(_chosen, spaces);
    return [
      if (!shown.any((space) => space.selectable) && _chosen.isEmpty)
        ListTile(
          key: const ValueKey('visibility-no-spaces'),
          title: Text(l10n.visibilityNoSpaces),
        ),
      for (final space in shown)
        _space(space.id, space, ambiguous: ambiguous.contains(space.id)),
      for (final id in unlisted) _space(id, null),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MeSheet(
      title: visibilityFieldLabel(l10n, widget.field),
      button: FilledButton(
        key: const ValueKey('visibility-save'),
        onPressed: _choice.incomplete ? null : () => Navigator.of(context).pop(_choice),
        child: Text(l10n.commonSave),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RadioGroup<VisibilityAudience>(
              key: const ValueKey('visibility-card-radio-group'),
              groupValue: _audience,
              onChanged: (a) => setState(() => _audience = a ?? _audience),
              child: Column(
                children: [
                  for (final audience in widget.field.allowedAudiences)
                    RadioListTile<VisibilityAudience>(
                      key: ValueKey('visibility-audience-${audience.wire}'),
                      value: audience,
                      title: Text(audienceLabel(l10n, audience)),
                    ),
                ],
              ),
            ),
            if (_audience == VisibilityAudience.chosenSpaces) ...[MeHeading(l10n.meMySpaces), ..._spaces(context)],
          ],
        ),
      ),
    );
  }
}

/// #3281 — the personal home said in words; its server address is a detail.
class VisibilityHomeTile extends StatelessWidget {
  const VisibilityHomeTile({super.key, required this.home});

  final String home;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('visibility-home'),
      leading: const RowSign(Icons.home_outlined),
      title: Text(l10n.visibilityHomePlain),
      subtitle: Text(l10n.visibilityHomeDetails, style: ListTileTheme.of(context).subtitleTextStyle),
      // under the words of the line, and as quiet as what is said there
      expandedAlignment: AlignmentDirectional.centerStart,
      childrenPadding: const EdgeInsetsDirectional.only(
        start: MeSpace.s4 + MeLayout.faceSize + MeSpace.s3,
        end: MeSpace.s4,
        bottom: MeSpace.s2,
      ),
      children: [
        Text(
          l10n.visibilityHomeHeader(serverLabel(l10n, home)),
          key: const ValueKey('visibility-home-detail'),
          style: ListTileTheme.of(context).subtitleTextStyle,
        ),
      ],
    );
  }
}
