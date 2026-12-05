// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- where a person who runs several businesses opens the app, on this device, per account: the summary of
// their businesses (the default) or the last business they used.
import 'prefs_stores.dart';

/// The two places a person who runs several businesses may open on.
enum StartPage {
  summary('summary'),
  lastBusiness('last_business');

  const StartPage(this.wire);

  final String wire;

  static StartPage of(String? wire) =>
      wire == lastBusiness.wire ? lastBusiness : summary;
}

abstract interface class StartPageStore {
  Future<StartPage> read(String account);
  Future<void> write(String account, StartPage page);
}

class PrefsStartPageStore implements StartPageStore {
  const PrefsStartPageStore();

  static PrefsStringStore _of(String account) =>
      PrefsStringStore('start_page:$account');

  @override
  Future<StartPage> read(String account) async =>
      StartPage.of(await _of(account).read());

  @override
  Future<void> write(String account, StartPage page) =>
      _of(account).write(page == StartPage.summary ? null : page.wire);
}

/// Where the Demo and the tests keep the choice: in memory, for the session.
class InMemoryStartPageStore implements StartPageStore {
  final Map<String, StartPage> _pages = {};

  @override
  Future<StartPage> read(String account) async => _pages[account] ?? StartPage.summary;

  @override
  Future<void> write(String account, StartPage page) async => _pages[account] = page;
}
