// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The outline of the template chosen in the creation wizard: read once per template, shown on the confirmation,
// sent with the creation, and the judge of whether the server can start from it. #4746 -- apart from the
// onboarding screen's state.
import '../../../application/start_workspace.dart' show templateUsable;
import '../../../domain/template_outline.dart';

class OnboardingTemplateOutline {
  OnboardingTemplateOutline(this._read);

  final Future<TemplateOutline> Function(String templateId) _read;
  String? _for;
  Future<TemplateOutline>? _pending;
  TemplateOutline? _value;

  /// The outline of [templateId], read once while it stays the chosen one; [onArrived] runs when it arrives
  /// for the template still chosen.
  Future<TemplateOutline> of(String templateId, {required void Function() onArrived}) {
    if (_for != templateId || _pending == null) {
      _for = templateId;
      _value = null;
      _pending = _read(templateId).then((outline) {
        if (_for == templateId) {
          _value = outline;
          onArrived();
        }
        return outline;
      });
    }
    return _pending!;
  }

  /// What arrived for [templateId]; null for another template or before it arrived.
  TemplateOutline? valueFor(String? templateId) => _for == templateId ? _value : null;

  /// The chosen template's outline was asked for and says the server cannot start from it.
  bool refuses(String? templateId) => templateId != null && _for == templateId && !templateUsable(_value);
}
