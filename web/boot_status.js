// SPDX-License-Identifier: AGPL-3.0-or-later
// #5218 -- the app page's own status before Flutter's first frame. The page
// says it is opening DesKilo from its first paint (the markup is in
// index.html); this script says it in the visitor's language, removes it at
// Flutter's first frame, and turns it into a failure with a retry when a
// script of the start fails to load or the start stalls. It reads no address
// and logs nothing. tool/web/boot_status_test.mjs holds its contract.
(function (root) {
  'use strict';

  var LANGS = ['en', 'fr', 'de', 'es', 'it'];
  var TEXT = {
    en: {
      loading: 'Opening DesKilo…',
      failed: 'DesKilo could not start.',
      offline: 'You are offline: DesKilo could not start. Try again once the connection is back.',
      retry: 'Try again'
    },
    fr: {
      loading: 'Ouverture de DesKilo…',
      failed: 'DesKilo n’a pas pu démarrer.',
      offline: 'Vous êtes hors ligne : DesKilo n’a pas pu démarrer. Réessayez une fois la connexion rétablie.',
      retry: 'Réessayer'
    },
    de: {
      loading: 'DesKilo wird geöffnet …',
      failed: 'DesKilo konnte nicht starten.',
      offline: 'Sie sind offline: DesKilo konnte nicht starten. Versuchen Sie es erneut, sobald die Verbindung wieder besteht.',
      retry: 'Erneut versuchen'
    },
    es: {
      loading: 'Abriendo DesKilo…',
      failed: 'DesKilo no pudo iniciarse.',
      offline: 'No tiene conexión: DesKilo no pudo iniciarse. Vuelva a intentarlo cuando se restablezca la conexión.',
      retry: 'Reintentar'
    },
    it: {
      loading: 'Apertura di DesKilo…',
      failed: 'Non è stato possibile avviare DesKilo.',
      offline: 'È offline: non è stato possibile avviare DesKilo. Riprovi quando la connessione sarà tornata.',
      retry: 'Riprova'
    }
  };

  /// How long the start may take before the page offers to try again.
  var STALL_MS = 20000;

  /// The language the app itself would show: the one chosen in the app
  /// (kept by the app under flutter.locale_override), else the browser's.
  function pickLanguage(win) {
    try {
      var chosen = String(win.localStorage.getItem('flutter.locale_override') || '')
        .replace(/"/g, '').slice(0, 2).toLowerCase();
      if (LANGS.indexOf(chosen) >= 0) return chosen;
    } catch (e) { /* storage refused: the browser's language decides */ }
    var nav = win.navigator || {};
    var prefs = nav.languages || [nav.language || 'en'];
    for (var i = 0; i < prefs.length; i++) {
      var code = String(prefs[i]).slice(0, 2).toLowerCase();
      if (LANGS.indexOf(code) >= 0) return code;
    }
    return 'en';
  }

  /// Wires the status box of [doc] to the start of the app in [win]; null
  /// when the page has none.
  function install(win, doc) {
    var box = doc.getElementById('boot-status');
    if (!box) return null;
    var text = doc.getElementById('boot-status-text');
    var retry = doc.getElementById('boot-status-retry');
    var lang = pickLanguage(win);
    var words = TEXT[lang];
    box.setAttribute('lang', lang);
    text.textContent = words.loading;
    retry.textContent = words.retry;
    var state = 'loading';
    var timer = null;

    function done() {
      if (state === 'done') return;
      state = 'done';
      win.clearTimeout(timer);
      if (box.parentNode) box.parentNode.removeChild(box);
    }

    function fail() {
      if (state !== 'loading') return;
      state = 'failed';
      win.clearTimeout(timer);
      box.setAttribute('data-state', 'failed');
      text.setAttribute('role', 'alert');
      text.textContent = win.navigator && win.navigator.onLine === false ? words.offline : words.failed;
      retry.hidden = false;
      retry.focus();
    }

    retry.addEventListener('click', function () {
      retry.disabled = true;
      win.location.reload();
    });
    win.addEventListener('flutter-first-frame', done);
    // A script of the start that cannot be fetched: its error does not bubble,
    // the capture phase sees it.
    win.addEventListener('error', function (event) {
      var source = event && event.target;
      if (source && source !== win && source.tagName === 'SCRIPT') fail();
    }, true);
    timer = win.setTimeout(fail, STALL_MS);
    return { state: function () { return state; }, done: done, fail: fail };
  }

  root.deskiloBootStatus = { LANGS: LANGS, TEXT: TEXT, STALL_MS: STALL_MS, pickLanguage: pickLanguage, install: install };
  if (root.document) install(root, root.document);
})(typeof window !== 'undefined' ? window : globalThis);
