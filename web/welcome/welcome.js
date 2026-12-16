// SPDX-License-Identifier: AGPL-3.0-or-later
// DesKilo welcome page: language, theme, reveal-on-scroll, the hero and tour
// screens, the little floor plan you can book on, the network of businesses
// and the kinds of business. No dependencies.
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
    // A longer word moves a node, so the links are drawn again.
    relayoutNetwork();
  }

  // ---------- motion ----------
  // Everything that moves on its own can be stopped, and stays stopped: the
  // reader decides how long to look at a screen.
  var still = store('deskilo.welcome.still') === '1';
  function renderMotion() {
    root.classList.toggle('still', still);
    each('.motion-btn', function (b) {
      b.hidden = reduced;
      b.setAttribute('aria-pressed', String(still));
      b.setAttribute('aria-label', t(still ? 'motion.play' : 'motion.pause'));
      b.setAttribute('title', t(still ? 'motion.play' : 'motion.pause'));
    });
  }
  function moving() { return !still && !document.hidden; }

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
    if (reduced) return;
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
  function heroRotator() {
    var r = document.getElementById('hero-rotator');
    if (!r || reduced) return;
    var n = r.querySelectorAll('img').length;
    var i = 0;
    window.setInterval(function () {
      if (!moving()) return;
      i = (i + 1) % n;
      show(r, i);
    }, 3400);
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

  // ---------- the network ----------
  // Six nodes laid out by CSS; the links between them are drawn from where the
  // nodes actually are, so the same markup serves three columns and two.
  var relayoutNetwork = function () {};
  function network() {
    var section = document.getElementById('network');
    var stage = document.getElementById('net-stage');
    var svg = document.getElementById('net-lines');
    var bar = document.getElementById('net-bar');
    if (!section || !stage || !svg) return;
    var NS = 'http://www.w3.org/2000/svg';
    var nodes = {};
    each('#net-nodes .nnode', function (n) { nodes[n.getAttribute('data-node')] = n; });
    var scenes = section.querySelectorAll('.scene');
    var order = Array.prototype.map.call(scenes, function (s) { return s.getAttribute('data-scene'); });
    var links = Array.prototype.map.call(stage.querySelectorAll('#net-labels span'), function (label, i) {
      var path = document.createElementNS(NS, 'path');
      if (label.classList.contains('planned')) path.setAttribute('class', 'planned');
      var dot = document.createElementNS(NS, 'circle');
      dot.setAttribute('r', '4');
      svg.appendChild(path);
      svg.appendChild(dot);
      return { a: label.getAttribute('data-a'), b: label.getAttribute('data-b'), label: label, path: path, dot: dot, len: 0, phase: (i * 0.37) % 1 };
    });

    function place(l) {
      if (!l.len) return;
      var pt = l.path.getPointAtLength(l.phase * l.len);
      l.dot.setAttribute('cx', pt.x.toFixed(1));
      l.dot.setAttribute('cy', pt.y.toFixed(1));
    }
    function layout() {
      var box = stage.getBoundingClientRect();
      if (!box.width) return;
      svg.setAttribute('viewBox', '0 0 ' + box.width + ' ' + box.height);
      var c = {};
      Object.keys(nodes).forEach(function (k) {
        var r = nodes[k].getBoundingClientRect();
        c[k] = { x: r.left - box.left + r.width / 2, y: r.top - box.top + r.height / 2, w: r.width, h: r.height };
      });
      links.forEach(function (l) {
        var p = c[l.a], q = c[l.b];
        var mx = (p.x + q.x) / 2, my = (p.y + q.y) / 2;
        var cx = mx, cy = my;
        // A link that would run behind a third node bends around it, away
        // from the middle of the stage.
        var behind = null;
        Object.keys(c).forEach(function (k) {
          var o = c[k];
          if (k !== l.a && k !== l.b && Math.abs(o.x - mx) < o.w / 2 && Math.abs(o.y - my) < o.h / 2) behind = o;
        });
        if (behind) {
          var dx = q.x - p.x, dy = q.y - p.y, len = Math.sqrt(dx * dx + dy * dy) || 1;
          var nx = -dy / len, ny = dx / len;
          var reach = 2 * ((Math.abs(nx) > Math.abs(ny) ? behind.w : behind.h) / 2 + 20);
          var away = (mx + nx - box.width / 2) * (mx + nx - box.width / 2) + (my + ny - box.height / 2) * (my + ny - box.height / 2) >=
            (mx - nx - box.width / 2) * (mx - nx - box.width / 2) + (my - ny - box.height / 2) * (my - ny - box.height / 2) ? 1 : -1;
          cx = mx + nx * reach * away;
          cy = my + ny * reach * away;
        }
        l.path.setAttribute('d', 'M' + p.x.toFixed(1) + ' ' + p.y.toFixed(1) + ' Q' + cx.toFixed(1) + ' ' + cy.toFixed(1) + ' ' + q.x.toFixed(1) + ' ' + q.y.toFixed(1));
        // The label sits on the middle of the curve, and stays inside the stage.
        var half = l.label.offsetWidth / 2 + 6;
        l.label.style.left = Math.max(half, Math.min(box.width - half, (p.x + 2 * cx + q.x) / 4)).toFixed(1) + 'px';
        l.label.style.top = ((p.y + 2 * cy + q.y) / 4).toFixed(1) + 'px';
        l.len = l.path.getTotalLength();
        place(l);
      });
    }
    relayoutNetwork = layout;

    var current = 0;
    var timer = 0;
    function stop() {
      if (timer) window.clearInterval(timer);
      timer = 0;
      section.classList.remove('playing');
    }
    function select(i) {
      current = (i + order.length) % order.length;
      var lit = (scenes[current].getAttribute('data-links') || '').split(' ');
      Array.prototype.forEach.call(scenes, function (s, j) { s.classList.toggle('on', j === current); });
      Object.keys(nodes).forEach(function (k) {
        var is = k === order[current];
        nodes[k].classList.toggle('on', is);
        nodes[k].setAttribute('aria-pressed', String(is));
      });
      links.forEach(function (l) {
        var is = lit.indexOf(l.a + '-' + l.b) >= 0;
        l.path.classList.toggle('on', is);
        l.dot.classList.toggle('on', is);
        l.label.classList.toggle('on', is);
      });
      if (bar) bar.style.width = ((current + 1) / order.length * 100) + '%';
    }
    function play() {
      if (timer) { stop(); return; }
      section.classList.add('playing');
      if (current === order.length - 1) select(0);
      timer = window.setInterval(function () {
        if (document.hidden) return;
        if (current === order.length - 1) { stop(); return; }
        select(current + 1);
      }, 6500);
    }
    Object.keys(nodes).forEach(function (k) {
      nodes[k].addEventListener('click', function () { stop(); select(order.indexOf(k)); });
    });
    document.getElementById('net-prev').addEventListener('click', function () { stop(); select(current - 1); });
    document.getElementById('net-next').addEventListener('click', function () { stop(); select(current + 1); });
    document.getElementById('net-play').addEventListener('click', play);

    section.classList.add('net-live');
    stage.classList.add('focus');
    select(0);
    layout();
    window.addEventListener('resize', layout);
    window.addEventListener('load', layout);
    if ('ResizeObserver' in window) new ResizeObserver(layout).observe(stage);

    if (reduced) return;
    // The dots travel only while the map is on screen and nothing is paused.
    var visible = false;
    var last = 0;
    function frame(ts) {
      if (!visible) { last = 0; return; }
      if (moving()) {
        var dt = last ? Math.min(ts - last, 64) : 16;
        links.forEach(function (l) { l.phase = (l.phase + dt / 4200) % 1; place(l); });
      }
      last = ts;
      window.requestAnimationFrame(frame);
    }
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (es) {
        var now = es[0].isIntersecting;
        if (now && !visible) { visible = true; window.requestAnimationFrame(frame); }
        visible = now;
      }).observe(stage);
    } else {
      visible = true;
      window.requestAnimationFrame(frame);
    }
  }

  // ---------- kinds of business ----------
  // Without this script the four kinds simply follow each other down the page.
  function businessTabs() {
    var host = document.getElementById('businesses');
    if (!host) return;
    var tabs = host.querySelectorAll('.biz-tab');
    var panels = host.querySelectorAll('.biz');
    function open(id) {
      if (!document.getElementById(id) || id.indexOf('biz-') !== 0) return;
      Array.prototype.forEach.call(panels, function (p) { p.classList.toggle('on', p.id === id); });
      Array.prototype.forEach.call(tabs, function (t) {
        var is = t.getAttribute('aria-controls') === id;
        t.classList.toggle('on', is);
        t.setAttribute('aria-selected', String(is));
        t.setAttribute('tabindex', is ? '0' : '-1');
      });
    }
    host.classList.add('tabbed');
    Array.prototype.forEach.call(tabs, function (t, i) {
      t.addEventListener('click', function () { open(t.getAttribute('aria-controls')); });
      t.addEventListener('keydown', function (e) {
        if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
        var next = tabs[(i + (e.key === 'ArrowRight' ? 1 : tabs.length - 1)) % tabs.length];
        next.focus();
        open(next.getAttribute('aria-controls'));
      });
    });
    // A link to one kind opens it first, so the page has somewhere to scroll to.
    each('a[href^="#biz-"]', function (a) {
      a.addEventListener('click', function () { open(a.getAttribute('href').slice(1)); });
    });
    function fromHash() { open(window.location.hash.slice(1)); }
    window.addEventListener('hashchange', fromHash);
    fromHash();
    open(host.querySelector('.biz.on').id);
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
    if (reduced || !('IntersectionObserver' in window)) {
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
    function onScroll() { bar.classList.toggle('scrolled', window.scrollY > 8); }
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
    burger.addEventListener('click', function () {
      var open = !links.classList.contains('open');
      links.classList.toggle('open', open);
      burger.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    links.addEventListener('click', function (e) {
      if (e.target.tagName === 'A') { links.classList.remove('open'); burger.setAttribute('aria-expanded', 'false'); }
    });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { links.classList.remove('open'); burger.setAttribute('aria-expanded', 'false'); }
    });
    if (!('IntersectionObserver' in window)) return;
    var anchors = links.querySelectorAll('a');
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (!e.isIntersecting) return;
        Array.prototype.forEach.call(anchors, function (a) {
          a.classList.toggle('active', a.getAttribute('href') === '#' + e.target.id);
        });
      });
    }, { rootMargin: '-40% 0px -55% 0px' });
    Array.prototype.forEach.call(anchors, function (a) {
      var target = document.querySelector(a.getAttribute('href'));
      if (target) io.observe(target);
    });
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
    network();
    businessTabs();
    applyLanguage(pickLanguage());
    reveals();
    nav();
    heroRotator();
    storyTelling();
    window.requestAnimationFrame(function () { document.body.classList.add('loaded'); });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
