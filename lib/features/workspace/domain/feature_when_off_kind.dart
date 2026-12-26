// SPDX-License-Identifier: AGPL-3.0-or-later

/// What one switch of the Features page does when it is off. One of three kinds, so that a switch says whether its owner
/// loses a view, keeps a rule, or can record nothing new.
sealed class WhenOff {
  const WhenOff(this.what);

  /// What goes or what stays, in plain English for a developer; never shown to a person who uses the app.
  final String what;
}

/// Only what the app shows goes; the server does as before.
final class ShownNoMore extends WhenOff {
  /// [what] names the thing that goes.
  const ShownNoMore(super.what, {this.ownSentence = false});

  /// Whether an owner reads a sentence written for this switch: it has no page or button that could go, so the general
  /// one would be wrong.
  final bool ownSentence;
}

/// A stored rule or value goes on working although nobody can edit it any more.
final class KeepsApplying extends WhenOff {
  /// [what] names what keeps applying, then what goes; [functions] refuse to change it.
  const KeepsApplying(super.what, {this.functions = const []});

  /// The functions of the database that refuse a new or another choice while the switch is off; empty where only the app
  /// hides the editor. A function that takes the choice away or ends it goes on and stands here only for the other half.
  final List<String> functions;
}

/// The server refuses [functions] while the switch is off.
final class Refuses extends WhenOff {
  /// [functions] refuse today, [what] names what goes in the app.
  const Refuses(this.functions, super.what);

  /// The functions of the database a person or a device calls. Those that write; those that read only where the switch
  /// has no writing function of its own, because reading and closing what is open stays allowed.
  final List<String> functions;
}
