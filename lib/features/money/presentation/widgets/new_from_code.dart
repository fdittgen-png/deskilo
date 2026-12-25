// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first question of a new customer and of a new supplier: is the business on DesKilo, and what is its code? With a
// code the business states its own details, so nothing else is typed. Both forms hold one of these.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import 'billing_party_link_texts.dart';

/// Makes the record of the business behind a typed code, under a request id.
typedef AskByCode = Future<CommandOutcome<NewLinkedRecord>> Function(String code, String requestId);

/// The way to a new [kind] of [workspaceId] from a code: how a form asks for it, and what is said once it was made.
class NewByCode {
  const NewByCode(this._ref, {required this.workspaceId, required this.kind});

  final WidgetRef _ref;
  final String workspaceId;
  final NewLinkedRecordKind kind;

  /// Asks for the record. The commands are read when it is asked: the form opens for typing by hand without them, and may
  /// outlive the page below it.
  AskByCode get ask {
    final container = ProviderScope.containerOf(_ref.context, listen: false);
    return (code, requestId) =>
        container.read(businessLinkCommandProvider).newRecord(workspaceId, kind, code, requestId);
  }

  /// Reads the links again and says what became of the code: [record] waits for its business, or was here before.
  void tell(BuildContext context, NewLinkedRecord record) {
    switch (kind) {
      case NewLinkedRecordKind.customer:
        _ref.invalidate(billingPartyLinksProvider(workspaceId));
      case NewLinkedRecordKind.supplier:
        _ref.invalidate(partyLinksProvider((workspaceId, PartyLinkKind.supplier)));
    }
    final l10n = context.l10n;
    // while the screen is filmed a real business keeps its invented name here too
    final name = filmedName(_ref, record.recordId, record.name);
    AppSnack.success(context, record.replayed ? l10n.newFromCodeKnown(name) : l10n.newFromCodeWaits(name));
  }
}

/// The code of one open form: what is typed, the request it belongs to and what was wrong with it.
class NewFromCode {
  NewFromCode(this._ask);

  /// The key the code's problem has among those of a form.
  static const fieldKey = 'new-from-code';

  final AskByCode _ask;
  final TextEditingController _code = TextEditingController();
  String _requestId = newRequestId();
  String? _seen;
  String? _problem;

  /// Whether a code stands in the field: the other fields are gone then.
  bool get typed => _code.text.trim().isNotEmpty;

  /// What was wrong with the last request, under the key of the field.
  Map<String, String> get problems => {fieldKey: ?_problem};

  /// Asks for the business of the typed code; null when nothing was made, and then [problems] says why. Pressed again
  /// after a lost answer it is the same request.
  Future<NewLinkedRecord?> ask(AppLocalizations l10n) async {
    _problem = null;
    final outcome = await _ask(_code.text, _requestId);
    if (outcome case CommandDone(value: final record)) return record;
    _problem = switch (outcome) {
      CommandRefused(:final refusal)
          when billingPartyLinkRefusalKindOf(refusal) == BillingPartyLinkRefusalKind.unknownBusiness =>
        l10n.newFromCodeBad,
      CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? l10n.newFromCodeNoAnswer,
      _ => billingPartyLinkProblemText(l10n, outcome),
    };
    return null;
  }

  /// The question, the field under it, and what a typed code means; [onChanged] redraws the form. The question stands over
  /// the field because it is longer than a field's label may be on a phone with large text.
  List<Widget> widgets(AppLocalizations l10n, VoidCallback onChanged, {bool enabled = true, bool showProblem = false}) => [
    Text(l10n.newFromCodeField, key: const ValueKey('new-from-code-question')),
    const FormGap.small(),
    AppTextField(
      key: const ValueKey('new-from-code'),
      controller: _code,
      fieldKey: fieldKey,
      label: l10n.newFromCodeLabel,
      helper: typed ? l10n.newFromCodeHelp : null,
      error: showProblem ? _problem : null,
      enabled: enabled,
      autocorrect: false,
      onChanged: (text) {
        // another code is another intention
        if (text != _seen) _requestId = newRequestId();
        _seen = text;
        _problem = null;
        onChanged();
      },
    ),
    const FormGap(),
  ];

  void dispose() => _code.dispose();
}
