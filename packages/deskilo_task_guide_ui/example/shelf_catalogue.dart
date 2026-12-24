// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a recording of the shelf may say: its pages, the names of its controls
// and what can be done with them. Everything else stays out of a recording.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';

import 'shelf_words.dart';

/// The page with all books.
const shelfPage = '/';

/// The page with the form of a new book.
const bookPage = '/book';

/// What a control is called that is not on the list of names.
const _unnamed = 'other';

/// The keys of the controls a recording names and a guide points at.
const _controls = {'book-add', 'book-title', 'book-lent', 'book-save'};

/// Serves [CaptureActions]: the id of each thing a person can do.
const shelfActions = CaptureActions(
  openScreen: 'shelf.open',
  tap: 'shelf.tap',
  commitField: 'shelf.fill',
  command: 'shelf.command',
  openWindow: 'shelf.window',
  closeWindow: 'shelf.window_closed',
);

/// Serves [ControlNames]: the listed keys are names, every other control is
/// [_unnamed], and the controls of the recorder and the guide do not count.
final shelfNames = ControlNames(
  exact: _controls,
  patterns: const [],
  unnamed: _unnamed,
  ownPrefixes: const ['recording-', 'guide-'],
);

/// A tap and a field are done with the control that is their target.
String? _itself(String target) => target;

const _anywhere = 'shelf.anywhere';

/// Serves [ActionRegistry]: the actions, their results and the words that may
/// stand in a recording.
final shelfRegistry = ActionRegistry(
  contractVersion: 1,
  surfaces: const [RecorderSurface(_anywhere)],
  actions: const [
    ActionSpec(
      'shelf.open',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.openScreen,
      targets: {shelfPage, bookPage},
      payloadFields: {'label'},
    ),
    ActionSpec(
      'shelf.tap',
      surface: _anywhere,
      kind: ActionKind.select,
      generic: GenericAction.tap,
      targets: {..._controls, _unnamed},
      payloadFields: {'label'},
      controlOf: _itself,
    ),
    ActionSpec(
      'shelf.fill',
      surface: _anywhere,
      kind: ActionKind.fieldCommit,
      generic: GenericAction.commitField,
      targets: {..._controls, _unnamed},
      payloadFields: {'label'},
      controlOf: _itself,
    ),
    ActionSpec(
      'shelf.command',
      surface: _anywhere,
      kind: ActionKind.submit,
      generic: GenericAction.command,
      targets: {'save'},
      outcomes: {'shelf.kept', 'shelf.refused'},
    ),
    ActionSpec(
      'shelf.window',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.openWindow,
    ),
    ActionSpec(
      'shelf.window_closed',
      surface: _anywhere,
      kind: ActionKind.navigate,
      generic: GenericAction.closeWindow,
    ),
  ],
  outcomes: const [
    OutcomeSpec('shelf.kept', state: ObservationState.confirmed),
    OutcomeSpec('shelf.refused', state: ObservationState.refused),
  ],
  prerequisites: const [],
  safeFields: {'label': SafeField('label', ShelfText.byKey.keys.toSet())},
  acceptsPage: const ShelfPages().holds,
  unnamedControl: _unnamed,
);

/// Serves [PageCatalogue]: the two pages, both open to everybody.
class ShelfPages implements PageCatalogue {
  /// The one catalogue of the shelf.
  const ShelfPages();

  @override
  bool holds(String page) => page == shelfPage || page == bookPage;

  @override
  String? pageOf(String? pattern) =>
      pattern != null && holds(pattern) ? pattern : null;

  @override
  String? pageOpened(String? target, Map<String, String> payload) =>
      pageOf(target);

  @override
  String? pageOfSurface(String? id) => shelfRegistry.surface(id)?.page;

  @override
  String? pageOfAction(String? id) =>
      pageOfSurface(shelfRegistry.action(id)?.surface);

  @override
  String? entryOf(String page) => pageOf(page);
}
