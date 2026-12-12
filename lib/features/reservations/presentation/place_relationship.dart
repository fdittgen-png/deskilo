// SPDX-License-Identifier: AGPL-3.0-or-later
bool relatedPlace(Map<String, String> parent, String? a, String? b) {
  bool ancestor(String? id, String? child) {
    final seen = <String>{};
    while (child != null && seen.add(child)) {
      if (child == id) return true;
      child = parent[child];
    }
    return false;
  }

  return a == null || ancestor(a, b) || ancestor(b, a);
}
