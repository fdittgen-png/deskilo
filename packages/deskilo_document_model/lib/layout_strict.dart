// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the reader of a layout passes over in silence, found and refused.
import 'package:xml/xml.dart';

import 'layout_units.dart';
import 'layout_vocabulary.dart';

/// The elements that hold other elements. The others hold text or nothing, and the reader does not look for elements in
/// them.
const Set<String> _containers = {
  LayoutXml.root,
  ...LayoutXml.zones,
  LayoutXml.box,
  LayoutXml.columns,
  LayoutXml.column,
  LayoutXml.table,
  LayoutXml.row,
};

/// Refuses what [root] says and the reader does not hear: an attribute no element of that name has, text straight in the
/// root or in a zone, and a second zone or recipient. [root] has been read already, so every element is one of the
/// vocabulary.
void refuseWhatIsPassedOver(XmlElement root) {
  final seen = <String>{};
  for (final child in root.childElements) {
    final name = child.name.local;
    if (!seen.add(name)) {
      throw LayoutException(LayoutError.doubledZone, '${LayoutXml.root}/$name');
    }
  }
  _refuseIn(root, LayoutXml.root);
}

/// [refuseWhatIsPassedOver] for [element], which stands at [path], and everything inside it.
void _refuseIn(XmlElement element, String path) {
  final name = element.name.local;
  final known = LayoutXml.attributes[name] ?? const [];
  for (final attribute in element.attributes) {
    final written = attribute.name.qualified;
    if (!known.contains(written)) {
      throw LayoutException(LayoutError.badAttribute, '$path/@$written');
    }
  }
  if (name == LayoutXml.root || LayoutXml.zones.contains(name)) _refuseLooseText(element, path);
  if (!_containers.contains(name)) return;
  for (final child in element.childElements) {
    _refuseIn(child, '$path/${child.name.local}');
  }
}

/// Refuses text that stands straight in [element] and is not blank. Its first line is part of the place: a path alone
/// does not say which text of a long zone is meant.
void _refuseLooseText(XmlElement element, String path) {
  for (final node in element.children) {
    if (node is! XmlText && node is! XmlCDATA) continue;
    final text = node.value?.trim() ?? '';
    if (text.isEmpty) continue;
    throw LayoutException(LayoutError.looseText, '$path: ${text.split('\n').first.trim()}');
  }
}
