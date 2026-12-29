// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner's yes to a new server: the line it gave out is pasted, the server at its address is asked who it is, and only when it is
// the one of the line does the form show what the owner agrees to.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/backend_settings.dart';
import '../../../../core/backend/connection_outcome.dart' show leftOutcomeUnknown;
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_move.dart';
import '../../providers/business_move_providers.dart';
import 'second_factor_sheet.dart';

/// The form's only field, by its key.
const _lineField = 'line';

/// The form of agreeing to a place on another server for the business [workspaceId].
class BusinessMoveForm extends ConsumerStatefulWidget {
  const BusinessMoveForm({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  ConsumerState<BusinessMoveForm> createState() => _BusinessMoveFormState();
}

class _BusinessMoveFormState extends ConsumerState<BusinessMoveForm> {
  late final _fields = FormControllers({_lineField: ref.read(offeredPlaceLineProvider)(widget.workspaceId)});

  /// The place whose server answered as itself, for the text [_checkedFor]; none while the text was changed or not checked.
  NewServerPlace? _place;
  String _checkedFor = '';
  String? _problem;
  bool _asking = false;

  String get _line => _fields.text(_lineField).trim();

  @override
  void initState() {
    super.initState();
    _fields[_lineField].addListener(_lineTyped);
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Another text is another server: what was shown goes, so nobody agrees to a server they did not see.
  void _lineTyped() {
    if (_line == _checkedFor || (_place == null && _problem == null)) return;
    setState(() {
      _place = null;
      _problem = null;
    });
  }

  /// Asks the server at the address of [place] who it is. Null when it is the one of the line, else why not.
  Future<String?> _ask(AppLocalizations l10n, NewServerPlace place) async {
    String? answered;
    final problem = await guardSave(
      domain: 'instance',
      message: 'new server not asked',
      action: () async => answered = await ref.read(installationAtProvider)(BackendEndpoint(place.address, place.key)),
      problem: (_) => l10n.businessMoveNoAnswer(place.address),
    );
    return problem ?? (answered == place.server ? null : l10n.businessMoveOtherServer(place.address));
  }

  /// Reads the pasted text and asks its server, or says what is wrong with it.
  Future<void> _check() async {
    final l10n = context.l10n;
    final asked = _line;
    setState(() {
      _asking = true;
      _place = null;
      _problem = null;
    });
    NewServerPlace? place;
    String? problem;
    try {
      place = NewServerPlace.parse(asked);
      problem = await _ask(l10n, place);
    } on PlaceTextRefused catch (refused) {
      // trace-exempt: the person reads what to do, and a pasted text is not repeated in a report
      problem = switch (refused.problem) {
        PlaceTextProblem.notAPlace => l10n.refusalMovePlaceText,
        PlaceTextProblem.notHttps => l10n.businessMoveNoHttps,
      };
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      // the text was changed while the answer was on its way
      if (asked != _line) return;
      _checkedFor = asked;
      _place = problem == null ? place : null;
      _problem = problem;
    });
  }

  /// Sends the yes to the place shown, with the second factor.
  Future<String?> _agree() async {
    final l10n = context.l10n;
    final place = _place!;
    if (ref.read(moveAsksSecondFactorProvider) && !await SecondFactorSheet.ask(context, ref)) {
      return l10n.refusalMoveSecondFactor;
    }
    if (!mounted) return null;
    return guardSave(
      domain: 'instance',
      message: 'move not agreed',
      action: () => ref.read(agreeToMoveProvider)(widget.workspaceId, place),
      problem: (error) => leftOutcomeUnknown(error)
          ? l10n.businessMoveNotCertain
          : knownRefusalText(l10n, error) ?? l10n.businessMoveNotDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.businessMoveTitle,
      submitLabel: l10n.businessMoveAgree,
      submitKey: const ValueKey('business-move-agree'),
      submitWaits: _place == null || _asking,
      onSubmit: _agree,
      builder: (context, _) => [
        AppTextField(
          key: const ValueKey('business-move-line'),
          controller: _fields[_lineField],
          fieldKey: _lineField,
          label: l10n.businessMoveLine,
          helper: l10n.businessMoveLineHelp,
          autocorrect: false,
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('business-move-check'),
            onPressed: _asking ? null : _check,
            child: Text(l10n.businessMoveCheck),
          ),
        ),
        if (_problem case final problem?) FieldProblem(key: const ValueKey('business-move-problem'), text: problem),
        if (_place case final place?) ..._shown(l10n, place),
      ],
    );
  }

  /// The new server, and what agreeing to it means.
  List<Widget> _shown(AppLocalizations l10n, NewServerPlace place) => [
    const FormGap(),
    Text(place.name, key: const ValueKey('business-move-server'), style: Theme.of(context).textTheme.titleMedium),
    Text(place.address),
    Text(l10n.businessMoveStandsIn(localizedCountryName(l10n, place.country))),
    const FormGap(),
    Text(l10n.businessMoveMeansWhole),
    Text(l10n.businessMoveMeansEnd),
    Text(l10n.businessMoveMeansBack),
  ];
}
