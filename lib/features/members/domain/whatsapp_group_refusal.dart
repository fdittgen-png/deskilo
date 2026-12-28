// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server took a change of a WhatsApp group not, or did not give somebody a group.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart' show TypedRefusal;

/// What was wrong, in the terms the pages have words for.
enum WhatsappGroupProblem {
  name({'name_malformed'}),
  purpose({'purpose_malformed'}),
  link({'whatsapp_link_malformed', 'whatsapp_group_not_shown'}),
  audience({'audience_malformed', 'audience_unknown'}),

  /// The group is gone, off, or not for this person: which of them is not said.
  unknownGroup({'whatsapp_group_unknown'}),

  /// Somebody added, deleted or moved a group while the list was open.
  listChanged({'changed_meanwhile'}),

  /// The person may not change the groups, or the function is off.
  notAllowed({}),

  /// A reason of the server this app has no words for.
  other({});

  const WhatsappGroupProblem(this.details);

  /// The details the server refuses with.
  final Set<String> details;

  /// The field of the form the problem is about; null when it is about none.
  String? get field => switch (this) {
    WhatsappGroupProblem.name => 'name',
    WhatsappGroupProblem.purpose => 'purpose',
    WhatsappGroupProblem.link => 'link',
    WhatsappGroupProblem.audience => 'audience',
    _ => null,
  };
}

/// A refusal of the server about a WhatsApp group; nothing was written.
class WhatsappGroupRefused implements TypedRefusal {
  const WhatsappGroupRefused(this.problem);

  /// The refusal with the SQLSTATE [code] and its [detail]; null when it is none about a group.
  static WhatsappGroupRefused? of(String? code, String? detail) {
    if (code != DkCode.dkx02 && code != DkCode.dkn01 && code != DkCode.dk409) return null;
    final text = detail ?? '';
    final named = WhatsappGroupProblem.values.where((problem) => problem.details.any((d) => text == d || text.contains('"$d"'))).firstOrNull;
    return WhatsappGroupRefused(named ?? (code == DkCode.dkn01 ? WhatsappGroupProblem.notAllowed : WhatsappGroupProblem.other));
  }

  final WhatsappGroupProblem problem;

  @override
  String toString() => 'WhatsappGroupRefused($problem)';
}
