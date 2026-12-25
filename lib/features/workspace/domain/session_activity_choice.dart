// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of activity somebody ticks beside the kind of business, and what became of each while the sheet is open:
// made, refused, or still to be made. Nothing here takes anything away: what a business has already stands. Pure Dart.
import '../../../core/ids/request_id.dart';
import 'session_variants.g.dart';

/// One box: a kind of activity, or, with [starter], one of the categories that kind starts with.
typedef ActivityBox = ({String variant, String? starter});

/// The boxes of one opening of the sheet.
class SessionActivityChoice {
  final Set<ActivityBox> _ticked = {};
  final Set<ActivityBox> _made = {};
  final Map<ActivityBox, String> _refused = {};
  final Map<ActivityBox, SameIntent> _intents = {};

  /// Whether the kind of business is saved already: a second try goes on with the activities alone.
  bool kindSaved = false;

  /// Whether [box] was made since the sheet opened.
  bool isMade(ActivityBox box) => _made.contains(box);

  /// Whether [box] is ticked and not made yet.
  bool isTicked(ActivityBox box) => _ticked.contains(box);

  /// Why [box] was not made at the last try; null when it was not refused.
  String? refusalOf(ActivityBox box) => _refused[box];

  /// Ticks [box] or unticks it. A kind that is unticked takes its starter categories with it.
  void toggle(ActivityBox box) {
    _refused.remove(box);
    if (_ticked.add(box)) return;
    _ticked.remove(box);
    if (box.starter != null) return;
    bool under(ActivityBox b) => b.variant == box.variant;
    _ticked.removeWhere(under);
    _refused.removeWhere((b, _) => under(b));
  }

  /// What is still to be made: each kind before its starter categories, in the order of the registry.
  List<ActivityBox> get toMake => [
    for (final MapEntry(key: code, value: variant) in sessionVariants.entries)
      for (final starter in [null, ...variant.starterCategories])
        if (_ticked.contains((variant: code, starter: starter))) (variant: code, starter: starter),
  ];

  /// The request id of [box] under [name]: the same at every try, so that an answer that was lost makes nothing twice.
  String requestIdOf(ActivityBox box, String name) => _intents.putIfAbsent(box, SameIntent.new).idFor(name);

  /// Remembers that [box] is there now.
  void made(ActivityBox box) {
    _ticked.remove(box);
    _refused.remove(box);
    _made.add(box);
  }

  /// Remembers why [box] was not made.
  void refused(ActivityBox box, String why) => _refused[box] = why;
}
