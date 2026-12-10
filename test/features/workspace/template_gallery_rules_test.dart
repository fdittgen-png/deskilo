// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- what the template gallery shows, apart from its state.
import 'package:deskilo/features/workspace/application/template_search.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_gallery/template_gallery_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _t = WorkspaceTemplate(id: 't-1', key: 'cowork', name: 'Coworking', tags: ['desks', 'cafe']);

bool _shows({Set<String> tags = const {}, bool checking = false, TemplateSearchResult? capability, bool words = true}) =>
    galleryShows(_t, tags: tags, checking: checking, capability: capability, byWords: () => words);

void main() {
  test('every chosen tag must be carried', () {
    expect(_shows(tags: {'desks'}), isTrue);
    expect(_shows(tags: {'desks', 'kitchen'}), isFalse);
  });

  test('while a capability search runs, nothing shows', () {
    expect(_shows(checking: true), isFalse);
  });

  test('an answered search decides: a template it did not match is hidden, whatever the words say', () {
    expect(_shows(capability: const TemplateSearchResult(capabilities: ['feature.carnets'])), isFalse);
  });

  test('an unavailable search shows nothing rather than guessing', () {
    expect(_shows(capability: const TemplateSearchResult(capabilities: ['x'], unavailable: true)), isFalse);
  });

  test('without a capability search, the words decide', () {
    expect(_shows(), isTrue);
    expect(_shows(words: false), isFalse);
  });
}
