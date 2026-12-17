// SPDX-License-Identifier: AGPL-3.0-or-later
// DesKilo welcome page: language, theme, reveal-on-scroll, the hero and tour
// screens, the little floor plan you can book on, the orbit of businesses
// around Me, the examples of business and the parts of Me. No dependencies.
(function () {
  'use strict';

  var root = document.documentElement;
  var LANGS = ['en', 'fr', 'de', 'es', 'it'];
  var GUIDE = 'https://fdittgen-png.github.io/deskilo/guide/';
  var reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var dict = window.DESKILO_I18N || {};

  function store(key, value) {
    try {
      if (value === undefined) return window.localStorage.getItem(key);
      window.localStorage.setItem(key, value);
    } catch (e) { /* private mode: the page works without it */ }
    return null;
  }

  // ---------- language ----------
  // English lives in the HTML itself; it is captured once so switching back
  // to English needs no second copy of the text.
  var english = { text: {}, html: {}, alt: {}, aria: {} };
  function each(sel, fn) { Array.prototype.forEach.call(document.querySelectorAll(sel), fn); }
  each('[data-i18n]', function (el) { english.text[el.getAttribute('data-i18n')] = el.textContent; });
  each('[data-i18n-html]', function (el) { english.html[el.getAttribute('data-i18n-html')] = el.innerHTML; });
  each('[data-i18n-alt]', function (el) { english.alt[el.getAttribute('data-i18n-alt')] = el.getAttribute('alt'); });
  each('[data-i18n-aria]', function (el) { english.aria[el.getAttribute('data-i18n-aria')] = el.getAttribute('aria-label'); });

  var lang = 'en';
  function t(key, vars) {
    var table = dict[lang] || {};
    var s = table[key] || (dict.en || {})[key] || english.text[key] || key;
    if (vars) Object.keys(vars).forEach(function (k) { s = s.split('{' + k + '}').join(vars[k]); });
    return s;
  }

  function pickLanguage() {
    var fromUrl = new URLSearchParams(window.location.search).get('lang');
    if (fromUrl && LANGS.indexOf(fromUrl) >= 0) return fromUrl;
    var saved = store('deskilo.welcome.lang');
    if (saved && LANGS.indexOf(saved) >= 0) return saved;
    var prefs = navigator.languages || [navigator.language || 'en'];
    for (var i = 0; i < prefs.length; i++) {
      var code = String(prefs[i]).slice(0, 2).toLowerCase();
      if (LANGS.indexOf(code) >= 0) return code;
    }
    return 'en';
  }

  function applyLanguage(next) {
    lang = next;
    var table = lang === 'en' ? {} : (dict[lang] || {});
    root.setAttribute('lang', lang);
    each('[data-i18n]', function (el) { var k = el.getAttribute('data-i18n'); el.textContent = table[k] || english.text[k]; });
    each('[data-i18n-html]', function (el) { var k = el.getAttribute('data-i18n-html'); el.innerHTML = table[k] || english.html[k]; });
    each('[data-i18n-alt]', function (el) { var k = el.getAttribute('data-i18n-alt'); el.setAttribute('alt', table[k] || english.alt[k]); });
    each('[data-i18n-aria]', function (el) { var k = el.getAttribute('data-i18n-aria'); el.setAttribute('aria-label', table[k] || english.aria[k]); });
    each('img[data-shot]', function (img) { img.src = 'img/' + img.getAttribute('data-shot') + '.' + lang + '.webp'; });
    // Guide links follow the language and keep the section they point at.
    function anchorOf(a) { var id = a.getAttribute('data-anchor'); return id ? '#' + id : ''; }
    each('a.guide-link', function (a) { a.href = GUIDE + lang + '.html' + anchorOf(a); });
    each('a.setup-guide-link', function (a) { a.href = GUIDE + 'setup-' + lang + '.html' + anchorOf(a); });
    document.title = t('meta.title');
    var desc = document.querySelector('meta[name="description"]');
    if (desc) desc.setAttribute('content', t('meta.desc'));
    // Phone layout labels each comparison cell with its column heading.
    var heads = document.querySelectorAll('.compare thead th');
    each('.compare tbody tr', function (tr) {
      Array.prototype.forEach.call(tr.querySelectorAll('td'), function (td, i) {
        var th = heads[i + 1];
        if (th) td.setAttribute('data-label', th.textContent);
      });
    });
    var select = document.getElementById('lang');
    if (select) select.value = lang;
    renderPlanStatus();
    renderMotion();
    renderLaunch();
    // The note beside Me repeats the tile at the front, in the new language.
    replaceOrbit();
  }

  // ---------- motion ----------
  // Everything that moves on its own can be stopped, and stays stopped: the
  // reader decides how long to look at a screen.
  // A reader whose system asks for less motion starts with everything still,
  // and can start it: the choice made on the page is the one that is kept.
  var savedStill = store('deskilo.welcome.still');
  var still = savedStill === '1' || (savedStill !== '0' && reduced);
  root.classList.add('can-move');
  function renderMotion() {
    root.classList.toggle('still', still);
    each('.motion-btn', function (b) {
      b.setAttribute('aria-pressed', String(still));
      b.setAttribute('aria-label', t(still ? 'motion.play' : 'motion.pause'));
      b.setAttribute('title', t(still ? 'motion.play' : 'motion.pause'));
    });
  }
  function moving() { return !still && !document.hidden; }

  // ---------- countdown to the public beta ----------
  // Nobody updates this by hand. The day is taken from the server's clock
  // (the Date header of a request to the page itself) and counted in Paris
  // time, so a visitor whose computer is set wrong still sees the right
  // number; the visitor's clock is only the fallback when the server cannot
  // be asked (a file opened from disk). On and after the date the block
  // says the public beta is open, again without anyone touching the page.
  var clockOffset = 0; // server time minus this computer's time, in ms
  var DAY = 86400000;
  function dayNumber(when) {
    // Calendar day in Paris, as a number of days since 1970-01-01.
    try {
      var parts = {};
      new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Paris', year: 'numeric', month: 'numeric', day: 'numeric' })
        .formatToParts(when).forEach(function (p) { parts[p.type] = p.value; });
      return Date.UTC(+parts.year, +parts.month - 1, +parts.day) / DAY;
    } catch (e) {
      return Date.UTC(when.getFullYear(), when.getMonth(), when.getDate()) / DAY;
    }
  }
  function renderLaunch() {
    var box = document.getElementById('launch');
    if (!box) return;
    var ymd = (box.getAttribute('data-launch') || '').split('-');
    var target = Date.UTC(+ymd[0], +ymd[1] - 1, +ymd[2]);
    if (isNaN(target)) return;
    var left = target / DAY - dayNumber(new Date(Date.now() + clockOffset));
    var dateText;
    try {
      dateText = new Intl.DateTimeFormat(lang === 'en' ? 'en-GB' : lang, { timeZone: 'UTC', day: 'numeric', month: 'long', year: 'numeric' }).format(new Date(target));
    } catch (e) { dateText = ymd.join('-'); }
    var n = document.getElementById('launch-n');
    var label = document.getElementById('launch-label');
    var date = document.getElementById('launch-date');
    var state = document.getElementById('launch-state');
    box.classList.toggle('is-open', left <= 0);
    if (left > 0) {
      n.hidden = false;
      n.textContent = new Intl.NumberFormat(lang).format(left);
      label.textContent = t(left === 1 ? 'launch.day' : 'launch.days');
      date.textContent = dateText;
    } else {
      n.hidden = true;
      label.textContent = t(left === 0 ? 'launch.today' : 'launch.open');
      date.textContent = left === 0 ? '' : t('launch.date', { d: dateText });
      state.textContent = t('launch.open');
    }
  }
  function startLaunchClock() {
    if (!document.getElementById('launch')) return;
    renderLaunch();
    if (window.fetch && /^https?:$/.test(window.location.protocol)) {
      var asked = Date.now();
      window.fetch(window.location.pathname, { method: 'HEAD', cache: 'no-store' }).then(function (r) {
        var server = Date.parse(r.headers.get('Date') || '');
        if (!isNaN(server)) {
          clockOffset = server - (asked + Date.now()) / 2;
          renderLaunch();
        }
      }).catch(function () { /* the visitor's clock stays the fallback */ });
    }
    // A page left open over midnight moves on to the next day by itself.
    window.setInterval(renderLaunch, 60000);
  }

  // ---------- theme ----------
  var savedTheme = store('deskilo.welcome.theme');
  if (savedTheme === 'light' || savedTheme === 'dark') root.setAttribute('data-theme', savedTheme);
  function isDark() {
    var forced = root.getAttribute('data-theme');
    if (forced) return forced === 'dark';
    return window.matchMedia('(prefers-color-scheme: dark)').matches;
  }

  // ---------- floor plan ----------
  var seats = [];
  var lastAction = null;
  function seatLabel(s) { return t('plan.seat_' + s.state, { d: s.id }); }
  function renderSeat(s) {
    s.el.className = 'seat ' + (s.state === 'free' ? '' : s.state);
    s.el.setAttribute('aria-pressed', s.state === 'mine' ? 'true' : 'false');
    s.el.disabled = s.state === 'taken' || s.state === 'in';
    s.el.setAttribute('aria-label', seatLabel(s));
    s.el.innerHTML = '';
    s.el.appendChild(document.createTextNode(s.id));
    if (s.who && (s.state === 'taken' || s.state === 'in')) {
      var who = document.createElement('span');
      who.className = 'who';
      who.textContent = s.who;
      s.el.appendChild(who);
    }
  }
  function renderPlanStatus() {
    var out = document.getElementById('plan-status');
    if (!out || !seats.length) return;
    seats.forEach(renderSeat);
    var free = seats.filter(function (s) { return s.state === 'free'; }).length;
    var line = t('plan.count', { n: free, t: seats.length });
    if (lastAction) line = t(lastAction.key, { d: lastAction.id }) + ' · ' + line;
    out.textContent = line;
  }
  function buildPlan() {
    var layout = [
      ['.r-main .desks', [['A1'], ['A2', 'taken', 'BK'], ['A3'], ['A4'], ['A5', 'in', 'CR'], ['A6']]],
      ['.r-studio .desks', [['S1', 'taken', 'AL'], ['S2']]],
      ['.r-meet .desks', [['M1']]]
    ];
    layout.forEach(function (room) {
      var host = document.querySelector(room[0]);
      if (!host) return;
      room[1].forEach(function (d) {
        var el = document.createElement('button');
        el.type = 'button';
        var s = { id: d[0], state: d[1] || 'free', who: d[2] || '', el: el };
        el.addEventListener('click', function () {
          if (s.state === 'free') {
            seats.forEach(function (o) { if (o.state === 'mine') o.state = 'free'; });
            s.state = 'mine';
            lastAction = { key: 'plan.booked', id: s.id };
          } else if (s.state === 'mine') {
            s.state = 'free';
            lastAction = { key: 'plan.released', id: s.id };
          }
          renderPlanStatus();
        });
        host.appendChild(el);
        seats.push(s);
      });
    });
    renderPlanStatus();
    // The plan lives a little while it is on screen: someone arrives, someone books.
    var floor = document.getElementById('floor');
    var visible = false;
    if ('IntersectionObserver' in window && floor) {
      new IntersectionObserver(function (es) { visible = es[0].isIntersecting; }).observe(floor);
    }
    var people = ['DM', 'EF', 'AL', 'BK', 'CR'];
    window.setInterval(function () {
      if (!visible || !moving()) return;
      var pool = seats.filter(function (s) { return s.state !== 'mine'; });
      var s = pool[Math.floor(Math.random() * pool.length)];
      if (s.state === 'taken') s.state = 'in';
      else if (s.state === 'in') { s.state = 'free'; s.who = ''; }
      else { s.state = 'taken'; s.who = people[Math.floor(Math.random() * people.length)]; }
      renderPlanStatus();
    }, 2600);
  }

  // ---------- rotators ----------
  function show(rotator, index) {
    var imgs = rotator.querySelectorAll('img');
    Array.prototype.forEach.call(imgs, function (img, i) { img.classList.toggle('on', i === index); });
  }
  function storyTelling() {
    var screen = document.getElementById('story-screen');
    var dots = document.getElementById('story-dots');
    var steps = document.querySelectorAll('.step');
    if (!screen || !steps.length) return;
    Array.prototype.forEach.call(steps, function () { dots.appendChild(document.createElement('i')); });
    function activate(i) {
      show(screen, i);
      Array.prototype.forEach.call(steps, function (s, j) { s.classList.toggle('on', j === i); });
      Array.prototype.forEach.call(dots.children, function (d, j) { d.classList.toggle('on', j === i); });
    }
    activate(0);
    if (!('IntersectionObserver' in window)) return;
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (e.isIntersecting) activate(Number(e.target.getAttribute('data-step')));
      });
    }, { rootMargin: '-45% 0px -45% 0px' });
    Array.prototype.forEach.call(steps, function (s) { io.observe(s); });
  }

  // ---------- the orbit ----------
  // Me stands in the middle and the kinds of business turn around it on a
  // flat ellipse: a tile at the back is small and passes behind the phone,
  // the one at the front is large and says what it has just put into Me.
  var replaceOrbit = function () {};
  function orbit() {
    var stage = document.getElementById('orbit');
    var list = document.getElementById('actors');
    if (!stage || !list) return;
    var items = list.children;
    var n = items.length;
    var toast = document.getElementById('orbit-toast');
    var toastT = document.getElementById('orbit-toast-t');
    var toastS = document.getElementById('orbit-toast-s');
    var TURN = Math.PI * 2;
    var FRONT = Math.PI / 2;
    var SPEED = TURN / 52000;   // one turn in 52 seconds
    var angle = FRONT;          // the first tile starts at the front
    var target = null;          // where a chosen tile has to come to
    var hold = 0;               // milliseconds the ring waits after a choice
    var grow = still ? 1 : 0;   // the tiles leave the phone when the page opens
    var active = -1;
    var hovering = false;
    var visible = true;
    var last = 0;
    stage.classList.add('live');

    function say(i) {
      active = i;
      Array.prototype.forEach.call(items, function (li, j) { li.classList.toggle('on', j === i); });
      var b = items[i].querySelector('.actor');
      toastT.textContent = b.querySelector('.a-name').textContent;
      toastS.textContent = b.querySelector('.sr').textContent;
      toast.className = 'orbit-toast ' + (b.className.match(/t-[a-z]+/) || [''])[0];
      // Restart the small entrance of the note.
      void toast.offsetWidth;
      toast.classList.add('pop');
    }

    function place() {
      var w = stage.clientWidth;
      var h = stage.clientHeight;
      var phone = w < 640;
      var rx = Math.min(w * (phone ? 0.42 : 0.44), 560) * grow;
      var ry = (phone ? 58 : Math.min(h * 0.2, 112)) * grow;
      var cx = w / 2;
      var cy = h * (phone ? 0.7 : 0.66);
      var best = -2;
      var front = 0;
      for (var i = 0; i < n; i++) {
        var a = angle + i * TURN / n;
        var sin = Math.sin(a);
        var depth = (sin + 1) / 2;   // 0 at the back, 1 at the front
        var scale = (phone ? 0.5 : 0.6) + depth * (phone ? 0.42 : 0.5);
        var li = items[i];
        li.style.transform = 'translate(' + (cx + rx * Math.cos(a)).toFixed(1) + 'px,' + (cy + ry * sin).toFixed(1) + 'px) translate(-50%,-50%) scale(' + (scale * (0.3 + 0.7 * grow)).toFixed(3) + ')';
        li.style.zIndex = sin > 0.12 ? 6 : 1;
        li.style.opacity = ((0.38 + depth * 0.62) * grow).toFixed(2);
        if (sin > best) { best = sin; front = i; }
      }
      if (front !== active) say(front);
    }
    replaceOrbit = function () { if (active >= 0) say(active); place(); };

    function near(to) {   // the shortest way round to an angle
      var d = (to - angle) % TURN;
      if (d > Math.PI) d -= TURN;
      if (d < -Math.PI) d += TURN;
      return d;
    }

    function frame(now) {
      var dt = Math.min(now - (last || now), 60);
      last = now;
      if (visible) {
        if (grow < 1 && moving()) grow = Math.min(1, grow + dt / 1500 * (1.25 - grow));
        if (target !== null) {
          var d = near(target);
          if (Math.abs(d) < 0.004) { angle = target; target = null; hold = 4200; }
          else angle += d * Math.min(1, dt * 0.007);
        } else if (hold > 0) {
          hold -= dt;
        } else if (moving() && !hovering) {
          angle += dt * SPEED;
        }
        place();
      }
      window.requestAnimationFrame(frame);
    }

    Array.prototype.forEach.call(items, function (li, i) {
      var b = li.querySelector('.actor');
      b.addEventListener('click', function () {
        target = FRONT - i * TURN / n;
        // With the animations stopped the tile comes to the front at once.
        if (still) { angle = target; target = null; grow = 1; place(); }
      });
      b.addEventListener('pointerenter', function () { hovering = true; });
      b.addEventListener('pointerleave', function () { hovering = false; });
    });
    window.addEventListener('resize', place);
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (entries) { visible = entries[0].isIntersecting; }).observe(stage);
    }
    if (still) grow = 1;
    place();
    window.requestAnimationFrame(frame);
  }

  // ---------- the examples of business ----------
  // Four cards in a row; the open one is wide and shows its screen.
  function examples() {
    var host = document.getElementById('xcards');
    if (!host) return;
    var cards = host.querySelectorAll('.xcard');
    host.classList.add('live');
    function open(card) {
      Array.prototype.forEach.call(cards, function (c) {
        var on = c === card;
        c.classList.toggle('on', on);
        c.querySelector('.x-head').setAttribute('aria-expanded', String(on));
      });
    }
    Array.prototype.forEach.call(cards, function (c) {
      c.querySelector('.x-head').addEventListener('click', function () { open(c); });
    });
    function fromHash() {
      var el = window.location.hash && document.getElementById(window.location.hash.slice(1));
      if (el && el.classList.contains('xcard')) open(el);
    }
    window.addEventListener('hashchange', fromHash);
    fromHash();
  }

  // ---------- the parts of Me ----------
  // Six names; the one chosen shows its two lines.
  function meParts() {
    var host = document.getElementById('me-pick');
    if (!host) return;
    var tabs = host.querySelectorAll('.me-tab');
    host.parentElement.classList.add('live');
    function choose(i, focus) {
      Array.prototype.forEach.call(tabs, function (tab, j) {
        var on = j === i;
        tab.classList.toggle('on', on);
        tab.setAttribute('aria-selected', String(on));
        tab.tabIndex = on ? 0 : -1;
        document.getElementById(tab.getAttribute('aria-controls')).classList.toggle('on', on);
      });
      if (focus) tabs[i].focus();
    }
    Array.prototype.forEach.call(tabs, function (tab, i) {
      tab.addEventListener('click', function () { choose(i, false); });
      tab.addEventListener('keydown', function (e) {
        var step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
        if (!step) return;
        e.preventDefault();
        choose((i + step + tabs.length) % tabs.length, true);
      });
    });
  }

  // ---------- reveal & nav ----------
  function reveals() {
    var items = document.querySelectorAll('.reveal');
    // Stagger siblings that enter together.
    Array.prototype.forEach.call(items, function (el) {
      var sibs = el.parentElement ? el.parentElement.querySelectorAll(':scope > .reveal') : [];
      var idx = Array.prototype.indexOf.call(sibs, el);
      if (idx > 0) el.style.setProperty('--d', Math.min(idx, 6) * 0.08 + 's');
    });
    if (still || !('IntersectionObserver' in window)) {
      Array.prototype.forEach.call(items, function (el) { el.classList.add('in'); });
      return;
    }
    // What is already on screen stays visible: no flash before the first paint.
    var h = window.innerHeight;
    Array.prototype.forEach.call(items, function (el) {
      if (el.getBoundingClientRect().top < h) el.classList.add('in');
    });
    root.classList.add('js');
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); }
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
    Array.prototype.forEach.call(items, function (el) { if (!el.classList.contains('in')) io.observe(el); });
  }

  function nav() {
    var bar = document.querySelector('.nav');
    var links = document.getElementById('nav-links');
    var burger = document.getElementById('burger');
    var anchors = links.querySelectorAll('a');
    var sections = document.querySelectorAll('main > section');
    var current;
    var pending = false;
    function update() {
      pending = false;
      bar.classList.toggle('scrolled', window.scrollY > 8);
      var id = '';
      var line = bar.offsetHeight + Math.min(140, window.innerHeight * 0.2);
      for (var i = 0; i < sections.length; i++) {
        if (sections[i].getBoundingClientRect().top > line) break;
        id = sections[i].id;
      }
      if (id === current) return;
      current = id;
      Array.prototype.forEach.call(anchors, function (a) {
        if (a.hash === '#' + id) a.setAttribute('aria-current', 'location');
        else a.removeAttribute('aria-current');
      });
    }
    function schedule() {
      if (!pending) window.requestAnimationFrame(update);
      pending = true;
    }
    function menu(open) {
      links.classList.toggle('open', open);
      burger.setAttribute('aria-expanded', String(open));
    }
    burger.addEventListener('click', function () {
      menu(!links.classList.contains('open'));
    });
    document.addEventListener('click', function (e) {
      if (!burger.contains(e.target)) menu(false);
    });
    document.addEventListener('focusin', function (e) {
      if (!bar.contains(e.target)) menu(false);
    });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && links.classList.contains('open')) {
        menu(false);
        burger.focus();
      }
    });
    window.addEventListener('scroll', schedule, { passive: true });
    window.addEventListener('resize', schedule);
    if ('ResizeObserver' in window) {
      var observer = new ResizeObserver(schedule);
      Array.prototype.forEach.call(sections, function (section) { observer.observe(section); });
    }
    update();
  }

  function init() {
    document.getElementById('lang').addEventListener('change', function (e) {
      var next = e.target.value;
      store('deskilo.welcome.lang', next);
      var url = new URL(window.location.href);
      url.searchParams.set('lang', next);
      window.history.replaceState(null, '', url);
      applyLanguage(next);
    });
    document.getElementById('theme').addEventListener('click', function () {
      var next = isDark() ? 'light' : 'dark';
      root.setAttribute('data-theme', next);
      store('deskilo.welcome.theme', next);
    });
    each('.motion-btn', function (b) {
      b.addEventListener('click', function () {
        still = !still;
        store('deskilo.welcome.still', still ? '1' : '0');
        renderMotion();
      });
    });
    // A link to a question opens it.
    function openTarget() {
      var el = window.location.hash && document.getElementById(window.location.hash.slice(1));
      if (el && el.tagName === 'DETAILS') el.open = true;
    }
    window.addEventListener('hashchange', openTarget);
    openTarget();
    buildPlan();
    orbit();
    examples();
    meParts();
    applyLanguage(pickLanguage());
    startLaunchClock();
    reveals();
    nav();
    storyTelling();
    window.requestAnimationFrame(function () { document.body.classList.add('loaded'); });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
