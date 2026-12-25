// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of activity somebody ticks beside the kind of business, and what became of each while the sheet is open:
// made, refused, or still to be made, and under which name. Nothing here takes anything away: what a business has already
// stands. Pure Dart.
import '../../../core/ids/request_id.dart';
import 'session_variants.g.dart';

/// One box: a kind of activity, or, with [starter], one of the categories that kind starts with.
typedef ActivityBox = ({String variant, String? starter});

/// A category that is in use: its name, and the kind of activity it is; null for one that is a name alone.
typedef StartedActivity = ({String name, String? variant});

/// How a box is called in the reader's language: by its name alone, and with its kind behind it.
typedef ActivityBoxWords = ({String Function(ActivityBox box) name, String Function(ActivityBox box) nameWithKind});

/// The longest name a category can have.
const int longestCategoryName = 40;

/// Whether two names are one to the business: capitals and spaces around a name do not make another.
bool _sameName(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

/// The boxes of one opening of the sheet.
class SessionActivityChoice {
  final Set<ActivityBox> _ticked = {};
  final Set<ActivityBox> _made = {};
  final Map<ActivityBox, String> _refused = {};
  final Map<ActivityBox, SameIntent> _intents = {};
  final Map<ActivityBox, String> _sentAs = {};
  final Set<ActivityBox> _refusedForGood = {};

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
    _refusedForGood.remove(box);
    if (_ticked.add(box)) return;
    _ticked.remove(box);
    if (box.starter != null) return;
    bool under(ActivityBox b) => b.variant == box.variant;
    _ticked.removeWhere(under);
    _refused.removeWhere((b, _) => under(b));
  }

  /// Every box there is: each kind before its starter categories, in the order of the registry.
  static final List<ActivityBox> _all = [
    for (final MapEntry(key: code, value: variant) in sessionVariants.entries)
      for (final starter in [null, ...variant.starterCategories]) (variant: code, starter: starter),
  ];

  /// What is still to be made, in the order in which it is saved.
  List<ActivityBox> get toMake => [
    for (final box in _all)
      if (_ticked.contains(box)) box,
  ];

  /// The name [box] has as a category, or will get beside the categories [held]. A starter category whose name belongs to
  /// another kind already, there or by a box saved before it, says its kind behind the name, as long as that is not longer
  /// than a name can be.
  String nameOf(ActivityBox box, List<StartedActivity> held, ActivityBoxWords words) {
    // A name that was sent stays: its answer may be lost, and under another name the same box would be made twice.
    if (_sentAs[box] case final sent?) return sent;
    final name = words.name(box);
    if (box.starter == null) return name;
    final longer = words.nameWithKind(box);
    for (final own in [name, longer]) {
      if (held.any((h) => h.variant == box.variant && _sameName(h.name, own))) return own;
    }
    final taken =
        held.any((h) => h.variant != box.variant && _sameName(h.name, name)) ||
        _sentAs.entries.any((sent) => sent.key.variant != box.variant && _sameName(sent.value, name)) ||
        toMake
            .takeWhile((before) => _all.indexOf(before) < _all.indexOf(box))
            .any((before) => before.variant != box.variant && _sameName(words.name(before), name));
    return taken && longer.length <= longestCategoryName ? longer : name;
  }

  /// Whether the business has [box]: made here, or among the categories [held]. A kind is there with any category of it, a
  /// starter category with its own name, alone or with the kind behind it.
  bool isThere(ActivityBox box, List<StartedActivity> held, ActivityBoxWords words) {
    if (isMade(box)) return true;
    final own = held.where((h) => h.variant == box.variant);
    // a kind that was refused is not there because one of its starter categories was made after it
    if (box.starter == null && !_refusedForGood.contains(box)) return own.isNotEmpty;
    final names = [words.name(box), if (box.starter != null) words.nameWithKind(box)];
    return own.any((h) => names.any((name) => _sameName(h.name, name)));
  }

  /// The request id of [box], sent as [name]: the same at every try, so that an answer that was lost makes nothing twice.
  String requestIdOf(ActivityBox box, String name) {
    _sentAs[box] = name;
    return _intents.putIfAbsent(box, SameIntent.new).idFor(name);
  }

  /// Remembers that [box] is there now.
  void made(ActivityBox box) {
    _ticked.remove(box);
    _refused.remove(box);
    _refusedForGood.remove(box);
    _made.add(box);
  }

  /// Remembers why [box] was not made. With [forGood] the answer is certain, such as a name that is taken: the next try may
  /// send another name. Without it the box may be there all the same, its answer lost.
  void refused(ActivityBox box, String why, {required bool forGood}) {
    _refused[box] = why;
    if (!forGood) return;
    _refusedForGood.add(box);
    _sentAs.remove(box);
  }
}
