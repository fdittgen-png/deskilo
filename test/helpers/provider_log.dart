// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In a debug build, and so in every test, Riverpod writes down each event of each provider for its developer tool, together with
// the provider, its state and its container. The log belongs to the process: it is never emptied, and the page it writes on is
// closed only while the container that opened it lives. So the first container a test disposes leaves that page open, and from
// then on the containers of every later test stay on it, in memory, until the process ends.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/src/internals.dart' show RiverpodDevtool;

/// Riverpod's log of this process, held open on a page of our own so that it can be closed and thrown away after each test.
class ProviderLog {
  /// Opens a page before any container of a test exists.
  ProviderLog.open() {
    _openPage();
    _ofThisProcess = this;
  }

  /// The log flutter_test_config.dart has opened; there is one for each process, as Riverpod has one.
  static ProviderLog? _ofThisProcess;

  /// Empties the log in the middle of a test that starts one app after another: the config does it only when a test has ended,
  /// and until then every app the test has already closed stays in memory.
  static void emptyWithinTest() => _ofThisProcess?.empty();

  /// The task with which Riverpod closes the page: kept here instead of run, because it would close it at once.
  void Function()? _closePage;

  /// A container without a provider: it only opens the page, and it has to live as long as the page is open.
  void _openPage() => runZoned(
    ProviderContainer.new,
    zoneSpecification: ZoneSpecification(scheduleMicrotask: (_, _, _, task) => _closePage = task),
  );

  /// Forgets everything the tests so far have written, and with it their providers and containers.
  void empty() {
    _closePage?.call();
    RiverpodDevtool.instance.frames.clear();
    _openPage();
  }
}
