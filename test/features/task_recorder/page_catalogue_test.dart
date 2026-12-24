// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one table of pages: every page a guide can stand on is known by a name
// or by its kind of record, and what a feature says of its own surfaces and
// actions names a page, a control and a message that exist.
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/domain/page_catalogue.dart';
import 'package:deskilo/features/task_recorder/domain/registry_ui.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pages without a name of their own: each shows the name of what is open
/// (a conversation, a business, a template, a recording), and the sign-in the
/// name of the app. This list only shrinks.
const _unnamed = {
  '/auth',
  '/discover/workspace',
  '/account-messages/thread',
  '/me/messages/thread',
  '/templates/detail',
  '/task-recorder/recording',
};

/// A step of [action] on [target], as a guide holds it; [anchor] is the
/// button a recorded command was started with.
GuideStep _step(String action, {String? target, String? anchor}) => GuideStep(
  id: 'g1',
  kind: GuideStepKind.perform,
  action: action,
  target: target,
  anchor: anchor,
);

void main() {
  test('every page a guide can stand on has a name or a kind of record', () {
    final unnamed = {
      for (final page in pageCatalogue.pages)
        if (pageCatalogue.titleOf(page) == null &&
            pageCatalogue.recordOf(page) == null)
          page,
    };
    expect(unnamed, _unnamed);
    expect(pageCatalogue.pages.toSet(), containsAll(uiRoutes));
    expect(pageCatalogue.pages.every(pageCatalogue.holds), isTrue);
  });

  test('a page of one record has a kind and no title', () {
    for (final page in pageCatalogue.pages.where(isPagePattern)) {
      expect(pageCatalogue.recordOf(page), isNotNull, reason: page);
      expect(pageCatalogue.titleOf(page), isNull, reason: page);
    }
  });

  test('a name is a message of the app', () {
    for (final page in pageCatalogue.pages) {
      final title = pageCatalogue.titleOf(page);
      if (title != null) expect(uiLabelKeys, contains(title), reason: page);
    }
  });

  test('an address with an id, a query or another tab is no page', () {
    for (final address in [
      '/money/quotes/4711',
      '/calendar?day=2026-12-24',
      '/me?tab=secret',
      'https://example.org/calendar',
      '',
    ]) {
      expect(pageCatalogue.holds(address), isFalse, reason: address);
      expect(pageCatalogue.pageOf(address), isNull, reason: address);
    }
    expect(pageCatalogue.pageOf(null), isNull);
  });

  test('a record is reached from its list', () {
    expect(pageCatalogue.entryOf('/calendar'), '/calendar');
    expect(pageCatalogue.entryOf('/money/quotes/:id/edit'), '/money/quotes');
    expect(pageCatalogue.entryOf('/res/:id'), '/calendar');
    expect(pageCatalogue.entryOf('/organisation/:id/overview'), isNull);
  });

  test('every surface of a feature is on a page a guide can open', () {
    for (final surface in recorderRegistry.surfaces) {
      final page = pageCatalogue.pageOfSurface(surface.id);
      if (surface.id.startsWith('ui.') ||
          surface.id.startsWith('navigation.') ||
          surface.recorderControl) {
        expect(page, isNull, reason: surface.id);
      } else {
        expect(page, isNotNull, reason: surface.id);
        expect(pageCatalogue.holds(page!), isTrue, reason: surface.id);
      }
    }
    expect(pageCatalogue.pageOfSurface('nobody.knows'), isNull);
    expect(
      pageCatalogue.pageOfAction(RecorderActions.viewDetails),
      '/calendar',
    );
  });

  test('a step points at the control its action is done with', () {
    String? control(String action, {String? target, String? anchor}) =>
        pageCatalogue.controlOf(_step(action, target: target, anchor: anchor));
    expect(control(RecorderActions.selectDate), 'reserve-date-button');
    expect(control(RecorderActions.selectPeriod), 'reserve-window-controls');
    expect(control(RecorderActions.switchView), 'reserve-seat-view-switch');
    // The booking has one button, whatever the recording was started with.
    expect(
      control(RecorderActions.confirmBooking, anchor: 'another-button'),
      'booking-confirm',
    );
    expect(
      control(RecorderActions.changeBookingField, target: 'for_whom'),
      'booking-for-member',
    );
    expect(
      control(RecorderActions.changeBookingField, target: 'accessories'),
      isNull,
    );
    expect(control(ScreenActions.tap, target: 'a-button'), 'a-button');
    expect(control(ScreenActions.commitField, target: 'a-field'), 'a-field');
    expect(
      control(ScreenActions.command, target: 'x', anchor: 'the-save'),
      'the-save',
    );
    expect(control(RecorderActions.viewDetails), isNull);
  });

  test('what an action says of itself exists in the app', () {
    for (final action in recorderRegistry.actions) {
      if (action.control case final control?) {
        expect(uiKeys, contains(control), reason: action.id);
      }
      if (pageCatalogue.askOf(action.id) case final ask?) {
        expect(uiLabelKeys, contains(ask), reason: action.id);
      }
    }
    expect(
      pageCatalogue.askOf(RecorderActions.selectDate),
      'guideActionSelectDate',
    );
    expect(pageCatalogue.askOf(null), isNull);
  });
}
