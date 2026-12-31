// SPDX-License-Identifier: AGPL-3.0-or-later
// The app page's own status before Flutter's first frame. The page says it is
// opening DesKilo from its first paint (the markup is in index.html); this
// script says it in the visitor's language and removes it at the first frame.
//
// It fetches the program and the engine itself and counts what arrives, so
// that the page says how far it is; Flutter's loader then finds these files in
// the browser's own store. While bytes arrive nothing has failed. The start
// has failed only when nothing has arrived for [QUIET_SECONDS], when the
// server does not hand out a file, or when the program ended with an error,
// and the page says which it is.
//
// After a broken line what has arrived stays. No browser keeps half a file, so
// the build also holds the program in small packed pieces
// (tool/web/versioned_build.mjs): the page fetches those that are missing, puts
// the program together and runs it, which its content policy allows for this
// one text alone. It does the same where the browser keeps no file this large,
// as in a private window, so that nothing travels twice. A build without
// pieces fetches the broken file once more.
//
// A part of the program that comes later is fetched the same way: the app is told
// how much of it is there, and when it does not come (lib/core/browser).
//
// It logs nothing and sends nothing. tool/web/boot_status_test.mjs holds its
// contract, tool/web/slow_start_probe.mjs tries it in a browser.
(function (root) {
  'use strict';

  var LANGS = ['en', 'fr', 'de', 'es', 'it'];
  var TEXT = {
    en: {
      loading: 'Opening DesKilo…',
      percent: 'Loading {n}%',
      amount: 'Loading, {n} MB so far',
      silent: 'DesKilo could not start: nothing has arrived for {n} seconds.',
      refused: 'DesKilo could not start: the server did not hand out one of its files.',
      program: 'DesKilo could not start: the program ended with an error.',
      offline: 'You are offline: DesKilo could not start. Try again once the connection is back.',
      retry: 'Try again'
    },
    fr: {
      loading: 'Ouverture de DesKilo…',
      percent: 'Chargement : {n} %',
      amount: 'Chargement : {n} Mo reçus',
      silent: 'DesKilo n’a pas pu démarrer : rien n’est arrivé depuis {n} secondes.',
      refused: 'DesKilo n’a pas pu démarrer : le serveur n’a pas fourni l’un de ses fichiers.',
      program: 'DesKilo n’a pas pu démarrer : le programme s’est arrêté sur une erreur.',
      offline: 'Vous êtes hors ligne : DesKilo n’a pas pu démarrer. Réessayez une fois la connexion rétablie.',
      retry: 'Réessayer'
    },
    de: {
      loading: 'DesKilo wird geöffnet …',
      percent: '{n} % geladen',
      amount: '{n} MB geladen',
      silent: 'DesKilo konnte nicht starten: Seit {n} Sekunden ist nichts mehr angekommen.',
      refused: 'DesKilo konnte nicht starten: Der Server hat eine der Dateien nicht geliefert.',
      program: 'DesKilo konnte nicht starten: Das Programm wurde mit einem Fehler beendet.',
      offline: 'Sie sind offline: DesKilo konnte nicht starten. Versuchen Sie es erneut, sobald die Verbindung wieder besteht.',
      retry: 'Erneut versuchen'
    },
    es: {
      loading: 'Abriendo DesKilo…',
      percent: 'Cargando: {n} %',
      amount: 'Cargando: {n} MB recibidos',
      silent: 'DesKilo no pudo iniciarse: no ha llegado nada en {n} segundos.',
      refused: 'DesKilo no pudo iniciarse: el servidor no entregó uno de sus archivos.',
      program: 'DesKilo no pudo iniciarse: el programa terminó con un error.',
      offline: 'No tiene conexión: DesKilo no pudo iniciarse. Vuelva a intentarlo cuando se restablezca la conexión.',
      retry: 'Reintentar'
    },
    it: {
      loading: 'Apertura di DesKilo…',
      percent: 'Caricamento: {n}%',
      amount: 'Caricamento: {n} MB ricevuti',
      silent: 'Non è stato possibile avviare DesKilo: da {n} secondi non arriva nulla.',
      refused: 'Non è stato possibile avviare DesKilo: il server non ha fornito uno dei suoi file.',
      program: 'Non è stato possibile avviare DesKilo: il programma si è interrotto con un errore.',
      offline: 'È offline: non è stato possibile avviare DesKilo. Riprovi quando la connessione sarà tornata.',
      retry: 'Riprova'
    }
  };

  /// How many seconds without a single byte are a failure.
  var QUIET_SECONDS = 20;

  /// The same after the program said an error: the page waits this long for a
  /// first frame that comes all the same.
  var QUIET_AFTER_ERROR = 5;

  /// How long the page still takes the clicks meant for "Try again" once the
  /// app is there.
  var SHIELD_MS = 700;

  /// How long to wait before a file is asked for again after the line broke.
  var AGAIN_MS = [1000, 2000, 4000];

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

  /// The engine variant Flutter's loader picks for this browser. It is handed
  /// to the loader as well, so that both always mean the same files.
  function engineVariant(win) {
    var intl = win.Intl || {};
    var nav = win.navigator || {};
    var blink = nav.vendor === 'Google Inc.' || String(nav.userAgent || '').indexOf('Edg/') >= 0;
    return blink && typeof win.ImageDecoder !== 'undefined' &&
      typeof intl.v8BreakIterator !== 'undefined' && typeof intl.Segmenter !== 'undefined' ? 'chromium' : 'full';
  }

  /// The files the start needs before anything runs, as Flutter's loader will
  /// ask for them: their name in the build and their address. Empty for a
  /// build this script does not know; the loader then does everything itself.
  function filesOfStart(win, doc, flutter, config) {
    var known = flutter.buildConfig || {};
    var build = (known.builds || [])[0] || {};
    if (build.compileTarget !== 'dart2js' || build.renderer !== 'canvaskit') return [];
    var at = function (base, name) {
      return new win.URL((base ? base.replace(/\/+$/, '') + '/' : '') + name, doc.baseURI).href;
    };
    var program = build.mainJsPath || 'main.dart.js';
    var files = [{ name: program, url: at(config.entrypointBaseUrl, program) }];
    if (config.canvasKitBaseUrl || known.useLocalCanvasKit) {
      var folder = config.canvasKitVariant === 'chromium' ? 'chromium/' : '';
      ['canvaskit.js', 'canvaskit.wasm'].forEach(function (name) {
        files.push({ name: 'canvaskit/' + folder + name, url: at(config.canvasKitBaseUrl || 'canvaskit', folder + name) });
      });
    }
    return files;
  }

  /// Wires the status box of [doc] to the start of the app in [win]; null
  /// when the page has none.
  function install(win, doc) {
    var box = doc.getElementById('boot-status');
    if (!box) return null;
    var text = doc.getElementById('boot-status-text');
    var progress = doc.getElementById('boot-status-progress');
    var bar = doc.getElementById('boot-status-bar');
    var retry = doc.getElementById('boot-status-retry');
    var lang = pickLanguage(win);
    var words = TEXT[lang];
    box.setAttribute('lang', lang);
    text.textContent = words.loading;
    retry.textContent = words.retry;

    // loading: the page works; failed: it says why not; done: the app is there.
    var state = 'loading';
    var files = []; // what the page waits for before the first frame
    var byUrl = {}; // every file this page has asked for, also after the first frame
    var sizes = {}; // the size of each file of the build, by its name
    var piece = 0; // how many bytes one piece holds; 0 where there are none
    var started = false; // whether Flutter's loader was let go, which happens once
    var quiet = 0; // seconds in which nothing arrived although the page was free to see it
    var arrivedNow = false;
    var saidError = false;
    var ticks = 0; // seconds since the page opened
    var patience = QUIET_SECONDS;
    var failure = null; // why the page last said that the start failed
    var letGo = null;
    var ofTheApp = []; // the names of the parts that hold the whole app
    var waits = []; // the parts of the program the running program waits for
    var telling = null; // the failure the program is being told of
    var told = null; // the share of them the app heard last
    var needsTheApp = false; // whether this start fetched the whole app before the first frame

    function put(sentence, n) { return sentence.replace('{n}', n); }

    /// How much of [some] files is there, from 0 to 1; null where a size is
    /// not known: never a guessed share.
    function shareOf(some) {
      var got = 0;
      var all = 0;
      some.forEach(function (f) {
        got += f.got;
        all = f.size && all !== null ? all + f.size : null;
      });
      return all && got <= all ? got / all : null;
    }

    /// Says how much is there: a share, else the amount.
    function show() {
      var got = files.reduce(function (sum, f) { return sum + f.got; }, 0);
      var busy = state === 'loading' && got > 0 && files.some(function (f) { return !f.there; });
      var share = busy ? shareOf(files) : null;
      if (share !== null) share = Math.floor(share * 100);
      progress.hidden = !busy;
      bar.hidden = share === null;
      if (share !== null) bar.value = share;
      if (busy) {
        progress.textContent = share !== null ? put(words.percent, share)
          : put(words.amount, (got / 1e6).toLocaleString(lang, { maximumFractionDigits: 1 }));
      }
    }

    /// Something arrived: a page that said that nothing comes goes on. A file
    /// the server refused and an error of the program stay what they are.
    function arrived() {
      arrivedNow = true;
      quiet = 0;
      if (state !== 'failed' || failure !== 'silent') return;
      state = 'loading';
      box.removeAttribute('data-state');
      text.setAttribute('role', 'status');
      text.textContent = words.loading;
      retry.hidden = true;
    }

    function fail(why) {
      if (state !== 'loading') return;
      state = 'failed';
      failure = why;
      if (why !== 'program' && win.navigator && win.navigator.onLine === false) why = 'offline';
      box.setAttribute('data-state', 'failed');
      text.setAttribute('role', 'alert');
      text.textContent = put(words[why], quiet);
      retry.hidden = false;
      retry.disabled = false;
      show();
      retry.focus();
    }

    function remove() {
      if (box.parentNode) box.parentNode.removeChild(box);
    }

    /// The app is there. A click on its way to "Try again" ends here, never on
    /// the page behind: the box is empty at once and leaves a moment later.
    function done() {
      if (state === 'done') return;
      var asked = state === 'failed';
      state = 'done';
      quiet = 0;
      if (!needsTheApp) neededTheApp(false);
      if (!asked) return remove();
      box.setAttribute('data-state', 'gone');
      box.setAttribute('aria-hidden', 'true');
      retry.disabled = true;
      win.setTimeout(remove, SHIELD_MS);
    }

    /// Once a second. A page that was too busy to look counts one second, not
    /// the time it was busy. While nothing comes it asks anew by itself: a
    /// request on a line that died never ends. Once the app is there it is the
    /// app that says it when a part of it does not come.
    function second() {
      ticks++;
      quiet = arrivedNow ? 0 : quiet + 1;
      arrivedNow = false;
      if (state === 'done') {
        if (quiet >= QUIET_SECONDS) waits.slice().forEach(function (wait) { wait.end(new Error('nothing has arrived')); });
        if (!waits.length) clock = win.clearInterval(clock);
        return;
      }
      if (saidError && quiet >= QUIET_AFTER_ERROR) fail('program');
      else if (quiet >= patience) fail('silent');
      if (state === 'failed' && failure === 'silent' && quiet > 0 && quiet % QUIET_SECONDS === 0) again();
    }
    var clock = win.setInterval(second, 1000);

    /// The file [name] of the build at [url], asked for once by this page.
    function fileAt(name, url, keep) {
      if (byUrl[url]) return byUrl[url];
      var size = sizes[name] || 0;
      return byUrl[url] = {
        name: name, url: url, size: size, piece: piece, kept: keep && piece && size > piece ? [] : null,
        got: 0, turn: 0, breaks: 0, asked: false, there: false, refused: false, ran: false, then: []
      };
    }

    /// Calls [then] once [file] is there or was refused, and asks for it.
    function want(file, then) {
      if (file.there) return then();
      file.then.push(then);
      if (!file.asked) receive(file);
    }

    /// [file] is there or was refused.
    function settled(file) {
      file.then.splice(0).forEach(function (then) { then(); });
    }

    /// Nobody waits for [file] any more. What has arrived of it stays.
    function leave(file) {
      if (file.there) return;
      file.turn++;
      file.stop();
      file.then = [];
      file.asked = file.refused = false;
      file.breaks = 0;
    }

    /// Adds what arrived of [file]; the bytes of the program stay here as well.
    function add(file, bytes) {
      file.got += bytes.length;
      if (file.kept) file.kept.push(bytes);
      arrived();
      show();
      tell();
    }

    /// Takes [file] back to its first [length] bytes, or to nothing where
    /// they were not kept.
    function backTo(file, length) {
      while (file.kept && file.got > length) {
        var last = file.kept.pop();
        var before = file.got - last.length;
        if (before < length) file.kept.push(last.subarray(0, length - before));
        file.got = Math.max(before, length);
      }
      if (!file.kept) file.got = 0;
    }

    /// The address and the end of the next piece of [file]; null when the
    /// file comes in one.
    function nextPiece(file) {
      if (!file.kept || file.got < file.piece) return null;
      var number = Math.min(Math.floor(file.got / file.piece), Math.ceil(file.size / file.piece) - 1);
      return {
        url: file.url + '.pieces/' + number + '.bin',
        start: number * file.piece,
        end: Math.min((number + 1) * file.piece, file.size)
      };
    }

    /// Reads [file] to its end and counts it: the whole file, or after a
    /// broken line the pieces that are missing.
    function receive(file) {
      var stop = win.AbortController ? new win.AbortController() : null;
      var turn = ++file.turn;
      var mine = function () { return file.turn === turn; };
      file.asked = true;
      file.stop = function () { if (stop) stop.abort(); };
      var piece = nextPiece(file);
      file.inPieces = Boolean(piece);
      backTo(file, piece ? piece.start : 0);
      win.fetch(piece ? piece.url : file.url, stop ? { signal: stop.signal } : {}).then(function (answer) {
        // A server that sends its start page for a missing file has not got it.
        if (!answer.ok || /^text\/html/i.test(answer.headers.get('content-type') || '')) {
          if (!mine()) return;
          file.turn++;
          file.refused = true;
          return settled(file);
        }
        if (!file.size && !answer.headers.get('content-encoding')) file.size = Number(answer.headers.get('content-length')) || 0;
        var finished = function () {
          if (!mine()) return;
          if (piece && file.got !== piece.end) throw new Error('a piece ended early');
          file.breaks = 0;
          if (piece && piece.end < file.size) return receive(file);
          file.there = true;
          show();
          settled(file);
        };
        if (!answer.body || !answer.body.getReader) {
          return answer.arrayBuffer().then(function (bytes) {
            if (mine()) add(file, new Uint8Array(bytes));
            finished();
          });
        }
        var reader = (piece ? answer.body.pipeThrough(new win.DecompressionStream('gzip')) : answer.body).getReader();
        return (function next() {
          return reader.read().then(function (part) {
            if (!mine()) return;
            if (part.done) return finished();
            add(file, part.value);
            return next();
          });
        })();
      }).catch(function () {
        // The line broke. It is asked for again, also while the page says so.
        if (!mine()) return;
        var wait = AGAIN_MS[Math.min(file.breaks++, AGAIN_MS.length - 1)];
        win.setTimeout(function () { if (mine()) receive(file); }, wait);
      });
    }

    /// Asks once more, at once, for every file that is not there yet.
    function again() {
      files.forEach(function (file) {
        if (file.there) return;
        file.stop();
        file.breaks = 0;
        receive(file);
      });
    }

    /// Whether the browser kept [file] itself, so that a script tag finds it.
    function stored(file) {
      if (file.inPieces) return win.Promise.resolve(false);
      return win.fetch(file.url, { cache: 'only-if-cached', mode: 'same-origin' }).then(function (answer) {
        if (answer.body) answer.body.cancel();
        return answer.ok;
      }).catch(function () { return false; });
    }

    /// [file] put together from its bytes, as the script that was about to be
    /// added. It answers with the address of the file: the program finds its
    /// later parts beside it.
    function putTogether(file) {
      var decoder = new win.TextDecoder();
      var script = doc.createElement('script');
      Object.defineProperty(script, 'src', { value: file.url });
      script.textContent = file.kept.map(function (bytes) { return decoder.decode(bytes, { stream: true }); }).join('');
      return script;
    }

    /// The program starts once, when every file of the start is there: from
    /// the browser's store, else from what this page put together.
    function startWhenAllThere(ofTheStart) {
      if (started) return;
      if (ofTheStart.some(function (f) { return f.refused; })) return fail('refused');
      if (!ofTheStart.every(function (f) { return f.there; })) return;
      started = true;
      show();
      var program = ofTheStart[0];
      stored(program).then(function (kept) {
        if (!kept && program.kept) {
          var script = putTogether(program);
          doc.head.append = function (asked) {
            delete doc.head.append;
            doc.head.append(asked.src === program.url ? script : asked);
          };
        } else if (!kept) {
          // It travels a second time, which nobody can count: it gets twice the time the first took.
          patience = QUIET_SECONDS + 2 * ticks;
        }
        program.kept = null;
        letGo();
      });
    }

    /// Runs the part [file] of the program, then calls [then] with an error or none.
    function run(file, then) {
      stored(file).then(function (kept) {
        var script;
        if (!kept && file.kept) {
          script = putTogether(file);
          file.kept = null;
          file.ran = true;
          doc.head.append(script);
          return then();
        }
        file.kept = null;
        script = doc.createElement('script');
        script.src = file.url;
        script.onload = function () { file.ran = true; then(); };
        script.onerror = function () { file.there = false; file.got = 0; then(new Error(file.name + ' did not run')); };
        doc.head.append(script);
      });
    }

    /// Whether the last start in this browser needed the whole app, as it does
    /// for somebody who is signed in. Said once [now] is known.
    function neededTheApp(now) {
      try {
        if (now === undefined) return win.localStorage.getItem('deskilo.start_needs_app') === '1';
        if (now) win.localStorage.setItem('deskilo.start_needs_app', '1');
        else win.localStorage.removeItem('deskilo.start_needs_app');
      } catch (e) { /* storage refused: the next start counts the app when the program asks for it */ }
      return false;
    }

    /// Tells the app, once it runs, how much of the parts it waits for is
    /// there: each per cent once, null where that is not known.
    function tell() {
      if (state !== 'done') return;
      var some = [];
      waits.forEach(function (wait) { some = some.concat(wait.files.filter(function (file) { return some.indexOf(file) < 0; })); });
      var share = some.length ? shareOf(some) : null;
      if (share !== null) share = Math.floor(share * 100);
      if (share === told) return;
      told = share;
      win.dispatchEvent(new win.CustomEvent('deskilo-part', { detail: share }));
    }

    /// How the program fetches its later parts: dart2js calls it with the
    /// addresses of all parts of one library. Before the first frame the page
    /// counts them with the files of the start, and says it when they do not
    /// come. After it the app is told how much is there and, after
    /// [QUIET_SECONDS] without a byte or for a file the server refuses, that
    /// it failed. Asked again, the page goes on with what has arrived.
    function fetchParts(urls, success, failed) {
      // The program asks three more times at once when it hears of a failure: these get the same answer.
      if (telling) return failed(telling);
      var wanted = urls.map(function (url) {
        var name = String(url).replace(/^.*\//, '');
        return fileAt(name, String(url), true);
      });
      var left = wanted.length;
      var over = false;
      var wait = {
        files: wanted,
        end: function (error) {
          if (over) return;
          over = true;
          waits.splice(waits.indexOf(wait), 1);
          tell();
          if (!error) return success();
          if (state !== 'done') return fail('refused');
          wanted.forEach(leave);
          telling = error;
          try { failed(error); } finally { telling = null; }
        }
      };
      if (!left) return success();
      waits.push(wait);
      if (state !== 'done') {
        wanted.forEach(function (file) { if (files.indexOf(file) < 0) files.push(file); });
        if (wanted.some(function (file) { return ofTheApp.indexOf(file.name) >= 0; })) neededTheApp(needsTheApp = true);
      } else if (!clock) {
        quiet = 0;
        clock = win.setInterval(second, 1000);
      }
      var one = function (error) {
        if (error) wait.end(error);
        else if (!--left) wait.end();
      };
      wanted.forEach(function (file) {
        want(file, function () {
          if (over) return;
          if (file.refused) one(new Error('the server did not hand out ' + file.name));
          else if (file.ran) one();
          else run(file, one);
        });
      });
      show();
      tell();
    }

    /// Lets Flutter's loader begin when what it needs has arrived. Called by
    /// flutter_bootstrap.js before it starts the loader.
    function follow(flutter) {
      if (!win.fetch || !win.URL || !win.Promise) return;
      var load = flutter.loader.load.bind(flutter.loader);
      flutter.loader.load = function (options) {
        var given = Object.assign({}, options);
        given.config = Object.assign({}, given.config);
        given.config.canvasKitVariant = given.config.canvasKitVariant || engineVariant(win);
        var known = filesOfStart(win, doc, flutter, given.config);
        if (!known.length) return load(options);
        sizes = flutter.deskiloSizes || {};
        piece = win.DecompressionStream && win.TextDecoder ? flutter.deskiloPiece || 0 : 0;
        ofTheApp = flutter.deskiloApp || [];
        return new win.Promise(function (resolve) {
          letGo = function () { resolve(load(given)); };
          var first = known.map(function (f, at) { return fileAt(f.name, f.url, at === 0); });
          // Somebody who was signed in the last time needs the whole app: it is counted, and fetched, from the beginning.
          var later = neededTheApp() ? ofTheApp.map(function (name) { return fileAt(name, new win.URL(name, first[0].url).href, true); }) : [];
          files = first.concat(later);
          win.dartDeferredLibraryMultiLoader = fetchParts;
          first.forEach(function (file) { want(file, function () { startWhenAllThere(first); }); });
          later.forEach(function (file) { want(file, function () { if (file.refused) fail('refused'); }); });
        });
      };
    }

    retry.addEventListener('click', function () {
      if (state !== 'failed') return;
      // Only a new page helps once the whole program runs, or where the server has
      // another build by now. What arrived whole is not fetched again.
      if ((started && !waits.length) || failure !== 'silent' || !files.length) {
        retry.disabled = true;
        win.location.reload();
        return;
      }
      arrived();
      again();
      show();
    });
    // The line is back: nobody has to press anything.
    win.addEventListener('online', function () { if (state === 'failed' && failure === 'silent') again(); });
    win.addEventListener('flutter-first-frame', done);

    // A script of the start that cannot be fetched: its error does not bubble,
    // the capture phase sees it. A part the program fetches later may be asked
    // for again by the program, so it only shortens the wait.
    win.addEventListener('error', function (event) {
      var source = event && event.target;
      if (source && source !== win) {
        if (source.tagName !== 'SCRIPT') return;
        if (/\.part\.js/.test(source.src || '')) saidError = true;
        else fail('refused');
        return;
      }
      // An error of a script that is not ours says nothing about the start,
      // and neither does the browser's note about a size that changed twice.
      var from = (event && event.filename) || '';
      if (!win.URL || from.indexOf(new win.URL('/', doc.baseURI).href) !== 0 || /ResizeObserver/.test(event.message || '')) return;
      saidError = true;
    }, true);
    win.addEventListener('unhandledrejection', function () { if (started) saidError = true; });

    doc.addEventListener('load', function (event) {
      var source = event && event.target;
      if (started && files.length && source && source.tagName === 'SCRIPT' && source.src === files[0].url) patience = QUIET_SECONDS;
    }, true);

    // The program's own scripts, letters and lists count as well: they arrive
    // after Flutter's loader was let go. While the program waits for a part of
    // itself only the bytes of that part count: a request that failed is told
    // here too, and the app has others under way.
    if (win.PerformanceObserver) {
      try {
        new win.PerformanceObserver(function () { if ((started && !waits.length) || !files.length) arrived(); }).observe({ type: 'resource' });
      } catch (e) { /* an old browser: the seconds without a byte count alone */ }
    }
    return { state: function () { return state; }, follow: follow };
  }

  root.deskiloBootStatus = { LANGS: LANGS, TEXT: TEXT, page: root.document ? install(root, root.document) : null };
})(typeof window !== 'undefined' ? window : globalThis);
