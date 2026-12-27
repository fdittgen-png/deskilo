// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The milestone a person picks for a piece of work.

/// Which milestone a piece of work is for, as the form holds it: what stood before, until the person picks another one.
class ProjectMilestonePick {
  ProjectMilestonePick(this._id, {this._extra = false});

  String? _id;
  bool _extra;
  bool _picked = false;

  /// The milestone; null for none.
  String? get id => _id;

  /// Whether an hour is invoiced beside the price of its milestone.
  bool get extra => _extra;

  /// Whether the person said anything: until then the server keeps what stands.
  bool get picked => _picked;

  /// Picks the milestone [id], or none. An hour is part of its price until the person says otherwise.
  void choose(String? id) {
    if (id == _id) return;
    _id = id;
    _extra = false;
    _picked = true;
  }

  /// Says whether an hour is an [extra] beside the price.
  void sayExtra({required bool extra}) {
    _extra = extra;
    _picked = true;
  }

  /// Forgets the milestone: another project has its own.
  void clear() {
    _id = null;
    _extra = false;
    _picked = false;
  }
}
