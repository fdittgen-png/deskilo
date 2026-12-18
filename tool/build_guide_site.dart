// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Renders the five wiki user guides as one static help site:
//
//   docs/wiki/User-Guide.md (+ fr de es it)  ->  web/guide/<lang>.html
//
// The look is web/guide/guide.css and behaviour web/guide/guide.js; this
// tool only decides the markup: a section card per `###` (audience chips,
// numbered steps, callouts, a scrollable phone for each screenshot), a
// table of contents, a role filter and search. The pages ship with the web
// app (`/guide/en.html`), read the screenshots from the app's own bundled
// copy (`assets/help/images`) and link every `app:` link into the live app.
//
//   dart run tool/build_guide_site.dart            write web/guide
//   dart run tool/build_guide_site.dart --check    fail when it is stale
import 'dart:convert';
import 'dart:io';

import 'package:markdown/markdown.dart' as md;

import 'build_user_guide.dart' show Family, families;
import 'guide_links.dart';

const outDir = 'web/guide';
const imageBase = '../assets/assets/help/images/';

/// Everything the page says that is not the guide, per language.
class Ui {
  const Ui({
    required this.search,
    required this.iAm,
    required this.levels,
    required this.sections,
    required this.menu,
    required this.theme,
    required this.empty,
    required this.top,
    required this.openApp,
    required this.footer,
    required this.title,
    required this.chapter,
    required this.structure,
    required this.seeAlso,
    required this.careful,
    required this.audience,
    required this.enlarge,
    required this.close,
    required this.describes,
  });
  final String search, iAm, sections, menu, theme, empty, top, openApp, footer, title, chapter;
  final Map<String, String> levels;
  final Map<String, String> structure; // lower-case skeleton word -> label key
  final String seeAlso, careful, audience;
  final String enlarge, close;
  final String describes; // '{v}' is the app version the guide was built with
}

const ui = <String, Ui>{
  'en': Ui(
    search: 'Search the guide  ( / )', iAm: 'I am', sections: '{n} sections', menu: 'Contents', theme: 'Light or dark', empty: 'Nothing matches. Try another word, or show everything.',
    top: 'Back to top', openApp: 'Open DesKilo', footer: 'DesKilo user guide — the screenshots show the demo workspace; every person and figure is invented.', title: 'DesKilo User Guide', chapter: 'Chapter',
    levels: {'member': 'Member', 'admin': 'Administrator', 'owner': 'Owner', 'operator': 'Server operator', 'everything': 'Everything'},
    structure: {'steps': 'steps', 'good to know': 'know', 'before you start': 'before', 'result': 'result'},
    seeAlso: 'see also', careful: 'careful', audience: 'audience',
    enlarge: 'Enlarge the screenshot', close: 'Close', describes: 'This guide describes DesKilo {v}.',
  ),
  'fr': Ui(
    search: 'Rechercher dans le guide  ( / )', iAm: 'Je suis', sections: '{n} sections', menu: 'Sommaire', theme: 'Clair ou sombre', empty: 'Rien ne correspond. Essayez un autre mot ou affichez tout.',
    top: 'Haut de page', openApp: 'Ouvrir DesKilo', footer: 'Guide utilisateur DesKilo — les captures montrent l’espace de démonstration ; toutes les personnes et tous les chiffres sont inventés.', title: 'Guide utilisateur DesKilo', chapter: 'Chapitre',
    levels: {'member': 'Membre', 'admin': 'Administrateur·rice', 'owner': 'Propriétaire', 'operator': 'Opérateur·rice du serveur', 'everything': 'Tout'},
    structure: {'étapes': 'steps', 'bon à savoir': 'know', 'avant de commencer': 'before', 'résultat': 'result'},
    seeAlso: 'voir aussi', careful: 'attention', audience: 'public',
    enlarge: 'Agrandir la capture', close: 'Fermer', describes: 'Ce guide décrit DesKilo {v}.',
  ),
  'de': Ui(
    search: 'Im Handbuch suchen  ( / )', iAm: 'Ich bin', sections: '{n} Abschnitte', menu: 'Inhalt', theme: 'Hell oder dunkel', empty: 'Nichts gefunden. Anderes Wort versuchen oder alles anzeigen.',
    top: 'Nach oben', openApp: 'DesKilo öffnen', footer: 'DesKilo Benutzerhandbuch — die Screenshots zeigen den Demo-Arbeitsbereich; alle Personen und Zahlen sind erfunden.', title: 'DesKilo Benutzerhandbuch', chapter: 'Kapitel',
    levels: {'member': 'Mitglied', 'admin': 'Administrator:in', 'owner': 'Inhaber', 'operator': 'Server-Betreiber:in', 'everything': 'Alles'},
    structure: {'schritte': 'steps', 'gut zu wissen': 'know', 'bevor sie beginnen': 'before', 'ergebnis': 'result'},
    seeAlso: 'siehe auch', careful: 'achtung', audience: 'zielgruppe',
    enlarge: 'Screenshot vergrößern', close: 'Schließen', describes: 'Dieses Handbuch beschreibt DesKilo {v}.',
  ),
  'es': Ui(
    search: 'Buscar en la guía  ( / )', iAm: 'Soy', sections: '{n} secciones', menu: 'Contenido', theme: 'Claro u oscuro', empty: 'Sin resultados. Pruebe otra palabra o muestre todo.',
    top: 'Ir arriba', openApp: 'Abrir DesKilo', footer: 'Guía de usuario de DesKilo — las capturas muestran el espacio de demostración; todas las personas y cifras son inventadas.', title: 'Guía de usuario de DesKilo', chapter: 'Capítulo',
    levels: {'member': 'Miembro', 'admin': 'Administrador/a', 'owner': 'Propietario', 'operator': 'Operador/a del servidor', 'everything': 'Todo'},
    structure: {'pasos': 'steps', 'conviene saber': 'know', 'antes de empezar': 'before', 'resultado': 'result'},
    seeAlso: 'véase también', careful: 'atención', audience: 'público',
    enlarge: 'Ampliar la captura', close: 'Cerrar', describes: 'Esta guía describe DesKilo {v}.',
  ),
  'it': Ui(
    search: 'Cerca nella guida  ( / )', iAm: 'Sono', sections: '{n} sezioni', menu: 'Indice', theme: 'Chiaro o scuro', empty: 'Nessun risultato. Prova un’altra parola o mostra tutto.',
    top: 'Torna su', openApp: 'Apri DesKilo', footer: 'Guida utente DesKilo — gli screenshot mostrano lo spazio dimostrativo; tutte le persone e le cifre sono inventate.', title: 'Guida utente DesKilo', chapter: 'Capitolo',
    levels: {'member': 'Membro', 'admin': 'Amministratore', 'owner': 'Proprietario', 'operator': 'Operatore del server', 'everything': 'Tutto'},
    structure: {'passaggi': 'steps', 'da sapere': 'know', 'prima di iniziare': 'before', 'risultato': 'result'},
    seeAlso: 'vedi anche', careful: 'attenzione', audience: 'destinatari',
    enlarge: 'Ingrandisci lo screenshot', close: 'Chiudi', describes: 'Questa guida descrive DesKilo {v}.',
  ),
};

/// The two books of the site and their titles, per language.
const bookTitles = <String, Map<String, String>>{
  'en': {'user': 'User guide', 'setup': 'Setup guide'},
  'fr': {'user': 'Guide utilisateur', 'setup': 'Guide de démarrage'},
  'de': {'user': 'Benutzerhandbuch', 'setup': 'Einrichtungsanleitung'},
  'es': {'user': 'Guía de usuario', 'setup': 'Guía de puesta en marcha'},
  'it': {'user': 'Guida utente', 'setup': 'Guida di avvio'},
};

/// `en.html` for the user guide, `setup-en.html` for the setup guide.
String pageName(String book, String lang) => book == 'user' ? '$lang.html' : '$book-$lang.html';

/// The other guides of this language, as the site names their pages: the wiki
/// page name -> (site page, slug -> anchor id), so a link into the other book
/// (`Setup-Guide#slug`) lands on the right card.
Map<String, ({String page, Map<String, String> idBySlug})> crossPages(String lang) {
  final out = <String, ({String page, Map<String, String> idBySlug})>{};
  for (final family in families) {
    final file = family.files[lang];
    if (file == null) continue;
    final source = File('docs/wiki/$file');
    if (!source.existsSync()) continue;
    final slugs = anchorSlugs(source.readAsStringSync());
    out[file.replaceFirst(RegExp(r'\.md$'), '')] = (
      page: pageName(family.name, lang),
      idBySlug: {for (final e in slugs.entries) e.value: e.key},
    );
  }
  return out;
}

/// A section's audience line -> its roles, in the order written: the key the
/// stylesheet and the filter know, and the guide's own word for the chip.
///
/// The words are a closed vocabulary per language. `·` also sits inside the
/// French gendered words (`Administrateur·rice`), so only ` · ` separates two
/// roles, and a word outside the vocabulary fails the build: it must never
/// quietly become "everyone" and slip through the member filter.
List<({String key, String label})> audienceRoles(String lang, String line, {String where = ''}) {
  final known = {
    for (final e in _wordsFor(lang).entries) e.value.toLowerCase(): e.key,
    for (final w in _permissionWords[lang] ?? const <String>[]) w.toLowerCase(): 'admin',
  };
  final roles = <({String key, String label})>[];
  for (final word in line.split(RegExp(r'\s+·\s+')).map((w) => w.trim()).where((w) => w.isNotEmpty)) {
    final key = known[word.toLowerCase()];
    if (key == null) throw StateError('$where: unknown audience "$word" ($lang) — use a word of _wordsFor');
    roles.add((key: key, label: word));
  }
  return roles;
}

/// "Administrator with the permission": an administrator, named as such.
const _permissionWords = <String, List<String>>{
  'en': ['Administrator with the permission'],
  'fr': ["Administrateur·rice avec l'autorisation"],
  'de': ['Administrator:in mit Berechtigung'],
  'es': ['Administrador/a con el permiso'],
  'it': ['Amministratore con il permesso'],
};

String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

class Section {
  Section(this.id, this.title, this.lines);
  final String id, title;
  final List<String> lines;
}

class Chapter {
  Chapter(this.id, this.title);
  final String id, title;
  final List<String> intro = [];
  final List<Section> sections = [];
}

final _anchor = RegExp(r'<!--\s*anchor:\s*([a-z][a-z0-9]*(?:\.[a-z0-9-]+)+)\s*-->');

/// Splits a guide into its title block and chapters. A chapter's `###`
/// sections each carry their anchor; the anchor id is the page's element id.
({List<String> head, List<Chapter> chapters}) split(String markdown) {
  final head = <String>[];
  final chapters = <Chapter>[];
  Chapter? chapter;
  Section? section;
  String? pending;
  var fenced = false;
  for (final line in markdown.split('\n')) {
    if (line.trimLeft().startsWith('```')) fenced = !fenced;
    final a = fenced ? null : _anchor.firstMatch(line);
    if (a != null) {
      pending = a.group(1);
      continue;
    }
    if (!fenced && line.startsWith('## ')) {
      chapter = Chapter(pending ?? 'chapter-${chapters.length}', line.substring(3).trim());
      chapters.add(chapter);
      section = null;
      pending = null;
      continue;
    }
    if (!fenced && line.startsWith('### ') && chapter != null) {
      section = Section(pending ?? 'section-${chapter.sections.length}', line.substring(4).trim(), []);
      chapter.sections.add(section);
      pending = null;
      continue;
    }
    if (line.trim().isNotEmpty) pending = null;
    if (section != null) {
      section.lines.add(line);
    } else if (chapter != null) {
      chapter.intro.add(line);
    } else {
      head.add(line);
    }
  }
  return (head: head, chapters: chapters);
}

String _html(String markdown) => md.markdownToHtml(markdown, extensionSet: md.ExtensionSet.gitHubFlavored);

/// One section's body: html, its screenshots and its roles.
typedef Rendered = ({String body, List<String> figures, List<({String src, String alt})> images, List<({String key, String label})> roles});

Rendered renderBody(
  String lang,
  List<String> lines,
  String title,
  Map<String, String> idBySlug,
  Map<String, ({String page, Map<String, String> idBySlug})> cross,
) {
  final u = ui[lang]!;
  var roles = <({String key, String label})>[];
  final cleaned = <String>[];
  var seenAudience = false;
  for (final line in lines) {
    final m = RegExp(r'^\*\*([^*:]+):\*\*\s*(.*)$').firstMatch(line);
    if (!seenAudience && m != null && m[1]!.toLowerCase() == u.audience) {
      seenAudience = true;
      roles = audienceRoles(lang, m[2]!, where: title);
      continue;
    }
    cleaned.add(line);
  }
  // The <details> blocks hold the wiki's full-length captures. The bundle ships
  // only the images the in-app help links (tool/build_help.dart drops these
  // blocks too), so a figure made from one points at a file that is not there
  // — and the GoDaddy package refuses a page with an image it cannot resolve.
  var html = _html(cleaned.join('\n').replaceAll(RegExp(r'<details>[\s\S]*?</details>\n?'), ''));

  final figures = <String>[];
  final images = <({String src, String alt})>[];
  html = html.replaceAllMapped(RegExp(r'<p>\s*(<img [^>]*>)\s*</p>|(<img [^>]*>)'), (m) {
    final tag = (m[1] ?? m[2])!;
    final src = RegExp(r'src="images/([^"]+)"').firstMatch(tag)?[1];
    if (src == null) return m[0]!;
    final wide = RegExp(r'width="(\d+)"').firstMatch(tag);
    final isWide = wide != null && int.parse(wide[1]!) > 400;
    // The phone scrolls (focus it, then the arrow keys); the button opens it large.
    images.add((src: '$imageBase$src', alt: title));
    figures.add('<figure class="shot${isWide ? ' wide' : ''}"><div class="screen" tabindex="0"><img loading="lazy" src="$imageBase$src" alt="${esc(title)}"></div>'
        '<button class="zoom" type="button" aria-label="${esc(u.enlarge)}: ${esc(title)}">⤢</button></figure>');
    return '';
  });

  // The skeleton's labels become small headings.
  html = html.replaceAllMapped(RegExp(r'<p><strong>([^<:]+)</strong></p>'), (m) {
    final key = u.structure[m[1]!.toLowerCase().trim()];
    return key == null ? m[0]! : '<h4 class="lbl lbl-$key">${m[1]}</h4>';
  });
  html = html.replaceAllMapped(RegExp(r'<p>(<strong>' + RegExp.escape(u.seeAlso) + r'[^<]*</strong>)', caseSensitive: false), (m) => '<p class="see-also">${m[1]}');
  html = html.replaceAllMapped(RegExp(r'<blockquote>\s*<p><strong>' + RegExp.escape(u.careful), caseSensitive: false), (m) => '<blockquote class="warn"><p><strong>${m[0]!.split('<strong>').last}');
  // Links: section links by id, app links out to the live app.
  html = html.replaceAllMapped(RegExp(r'href="#([^"]+)"'), (m) => 'href="#${idBySlug[m[1]] ?? m[1]}"');
  html = html.replaceAllMapped(RegExp(r'href="([A-Za-z0-9-]+)(?:#([^"]+))?"'), (m) {
    final other = cross[m[1]];
    if (other == null) return m[0]!;
    final id = m[2] == null ? null : other.idBySlug[m[2]];
    return 'href="${other.page}${id == null ? '' : '#$id'}"';
  });
  html = html.replaceAllMapped(RegExp('<a href="(${RegExp.escape(webAppBase)}[^"]*)"'), (m) => '<a class="app-link" target="_blank" rel="noopener" href="${m[1]}"');
  return (body: html, figures: figures, images: images, roles: roles.isEmpty ? [(key: 'all', label: _wordsFor(lang)['all']!)] : roles);
}

String renderPage(String lang, String markdown, {String book = 'user'}) {
  final u = ui[lang]!;
  final slugs = anchorSlugs(markdown);
  final idBySlug = {for (final e in slugs.entries) e.value: e.key};
  final cross = crossPages(lang);
  final parts = split(markdown);

  // Title block: the H1 and the tagline, minus the "other languages" line.
  final headText = parts.head.join('\n');
  final h1 = RegExp(r'^#\s+(.+)$', multiLine: true).firstMatch(headText)?[1] ?? u.title;
  var tagline = headText.replaceFirst(RegExp(r'^#\s+.+$', multiLine: true), '').trim();
  tagline = tagline.replaceAll(RegExp(r'\s*\*[^*]*\]\(User-Guide\)[^*]*\*|\s*\*(?:Autres langues|Other languages)[^*]*\*'), '').trim();
  tagline = tagline.replaceAll(RegExp(r'\s*\*[^*]*\[[^\]]+\]\((?:User-Guide|Guide-utilisateur|Benutzerhandbuch|Guia-de-usuario|Guida-utente)\)[^*]*\*'), '').trim();

  final toc = StringBuffer('<ol>');
  final main = StringBuffer();
  var number = 0;
  for (final c in parts.chapters) {
    final hasSections = c.sections.isNotEmpty;
    if (hasSections) number++;
    final tag = hasSections ? '${u.chapter} ${number.toString().padLeft(2, '0')}' : '';
    final intro = renderBody(lang, c.intro, c.title, idBySlug, cross);
    toc.write('<li data-id="${c.id}"><a class="chap" href="#${c.id}">${esc(c.title)}</a>');
    if (hasSections) toc.write('<ol>');
    if (hasSections) {
      main.write('<section class="chapter" id="${c.id}"><header><span class="no">$tag</span><h2>${esc(c.title)}</h2>');
      if (intro.body.trim().isNotEmpty) main.write('<div class="intro">${intro.body}</div>');
      main.write('</header>');
    }
    if (!hasSections) {
      // A chapter without sections (the "how to use" page) is one card.
      main.write(_card(c.id, c.title, intro, 'h2'));
    }
    for (final s in c.sections) {
      final r = renderBody(lang, s.lines, s.title, idBySlug, cross);
      toc.write('<li data-id="${s.id}"><a href="#${s.id}">${esc(s.title)}</a></li>');
      main.write(_card(s.id, s.title, r, 'h3'));
    }
    if (hasSections) {
      toc.write('</ol>');
      main.write('</section>');
    }
    toc.write('</li>');
  }
  toc.write('</ol>');

  final levels = ['member', 'admin', 'owner', 'operator', 'everything']
      .map((k) => '<button class="chip-btn" type="button" data-level="$k" aria-pressed="false">${esc(u.levels[k]!)}</button>')
      .join();
  final langs = ui.keys
      .map((l) => '<a class="chip-btn lang${l == lang ? ' cur' : ''}" href="${pageName(book, l)}" hreflang="$l" lang="$l"${l == lang ? ' aria-current="true"' : ''}>${l.toUpperCase()}</a>')
      .join();
  final books = bookTitles[lang]!;
  final bookNav = books.entries
      .map((e) => '<a class="book${e.key == book ? ' cur' : ''}" href="${pageName(e.key, lang)}"${e.key == book ? ' aria-current="page"' : ''}>${esc(e.value)}</a>')
      .join();

  return '''<!doctype html>
<html lang="$lang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' data:; style-src 'self'; script-src 'self'; base-uri 'none'; form-action 'none'">
<title>${esc(books[book]!)} · DesKilo</title>
<meta name="description" content="${esc(tagline.replaceAll(RegExp(r'[*_`]'), '').split('\n').first)}">
<link rel="icon" href="../favicon.png">
<link rel="stylesheet" href="guide.css">
</head>
<body data-book="$book">
<header class="bar">
  <button class="icon-btn menu-btn" type="button" aria-label="${esc(u.menu)}" aria-expanded="false">☰</button>
  <a class="brand" href="#top"><span class="brand-mark" aria-hidden="true"></span><span>DesKilo</span></a>
  <nav class="books" aria-label="${esc(u.menu)}">$bookNav</nav>
  <label class="search"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg><input type="search" placeholder="${esc(u.search)}" aria-label="${esc(u.search)}"></label>
  <button class="icon-btn theme-btn" type="button" aria-label="${esc(u.theme)}">◐</button>
</header>
<div class="layout" id="top">
  <nav class="toc" aria-label="${esc(u.menu)}">
    <div class="books books-m">$bookNav</div>
    <div class="langs">$langs</div>
    $toc
  </nav>
  <main>
    <div class="hero">
      <h1>${esc(h1)}</h1>
      ${_html(tagline)}
      <div class="filters" role="group" aria-label="${esc(u.iAm)}"><span class="lbl">${esc(u.iAm)}</span>$levels<span class="count" data-template="${esc(u.sections)}"></span></div>
      <p><a class="app-link" target="_blank" rel="noopener" href="$webAppBase">${esc(u.openApp)}</a></p>
    </div>
    $main
    <p class="empty">${esc(u.empty)}</p>
    <footer class="site">${esc(u.footer)} ${esc(u.describes.replaceAll('{v}', appVersion()))}</footer>
  </main>
</div>
<button class="to-top" type="button" aria-label="${esc(u.top)}">↑</button>
<dialog class="lightbox" aria-label="${esc(u.enlarge)}"><form method="dialog"><button class="icon-btn" type="submit" aria-label="${esc(u.close)}">✕</button></form><img alt=""></dialog>
<script src="../webmcp.js"></script>
<script src="guide.js"></script>
<script src="guide_webmcp.js"></script>
</body>
</html>
''';
}

/// The app version this guide was built with (`pubspec.yaml`, without the
/// build number): a release bump regenerates the site, so the published guide
/// always names the build it ships in.
String appVersion() =>
    RegExp(r'^version:\s*([^+\s]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;

String _card(String id, String title, Rendered r, String tag) {
  final roles = r.roles.map((k) => '<span class="role role-${k.key}">${esc(k.label)}</span>').join();
  final media = r.figures.isEmpty ? '' : '<div class="media">${r.figures.join()}</div>';
  return '<article class="section${r.figures.isEmpty ? ' no-media' : ''}" id="$id" data-roles="${r.roles.map((k) => k.key).toSet().join(' ')}">'
      '<header><$tag>${esc(title)} <a class="permalink" href="#$id" aria-label="link">#</a></$tag><div class="roles">$roles</div></header>'
      '<div class="body">${r.body}</div>$media</article>';
}

// ---------------------------------------------------------------- the index
// What the WebMCP tools of the guide pages answer from (#2502). The pages'
// CSP is `default-src 'none'; script-src 'self'`, so the index is a script
// that defines `window.__guideIndex[lang]`, one file per language, loaded by
// the page of that language only. One entry per section card, one line per
// entry: changing a paragraph changes exactly that entry's line.

/// The text of rendered markup: block ends become spaces, tags vanish,
/// entities are decoded, whitespace is collapsed.
String plainText(String html) {
  final spaced = html.replaceAll(RegExp(r'</(p|li|h[1-6]|blockquote|tr|div|ol|ul)>|<br\s*/?>', caseSensitive: false), ' ');
  return spaced
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

const _summaryMax = 400;

Map<String, Object> _entry(String id, String title, String book, Rendered r) {
  final firstParagraph = RegExp(r'<p[^>]*>([\s\S]*?)</p>').firstMatch(r.body);
  final text = plainText(r.body);
  var summary = firstParagraph == null ? text : plainText(firstParagraph[1]!);
  if (summary.length > _summaryMax) summary = '${summary.substring(0, _summaryMax - 1)}…';
  final appLinks = <String>[
    for (final m in RegExp('href="(${RegExp.escape(webAppBase)}[^"]*)"').allMatches(r.body)) m[1]!,
  ];
  return {
    'id': id,
    'family': book,
    'title': title,
    'roles': [for (final k in r.roles) k.key],
    'summary': summary,
    'text': text,
    'images': [for (final i in r.images) {'src': i.src, 'alt': i.alt}],
    'appLinks': appLinks,
  };
}

/// The index entries of one page, in page order.
List<Map<String, Object>> indexEntries(String lang, String markdown, {String book = 'user'}) {
  final slugs = anchorSlugs(markdown);
  final idBySlug = {for (final e in slugs.entries) e.value: e.key};
  final cross = crossPages(lang);
  final out = <Map<String, Object>>[];
  for (final c in split(markdown).chapters) {
    if (c.sections.isEmpty) {
      out.add(_entry(c.id, c.title, book, renderBody(lang, c.intro, c.title, idBySlug, cross)));
    }
    for (final s in c.sections) {
      out.add(_entry(s.id, s.title, book, renderBody(lang, s.lines, s.title, idBySlug, cross)));
    }
  }
  return out;
}

/// `web/guide/guide_index_<lang>.js`, for every language, both books.
Map<String, String> buildIndexes() {
  final out = <String, String>{};
  for (final lang in ui.keys) {
    final entries = <Map<String, Object>>[];
    for (final family in families) {
      final file = family.files[lang];
      if (file == null) continue;
      final source = File('docs/wiki/$file');
      if (!source.existsSync()) continue;
      entries.addAll(indexEntries(lang, source.readAsStringSync(), book: family.name));
    }
    final b = StringBuffer('// Generated by tool/build_guide_site.dart — do not edit.\n')
      ..write('window.__guideIndex=window.__guideIndex||{};\n')
      ..write('window.__guideIndex[${jsonEncode(lang)}]=[\n');
    for (var i = 0; i < entries.length; i++) {
      b
        ..write(jsonEncode(entries[i]).replaceAll('</', r'<\/'))
        ..write(i == entries.length - 1 ? '\n' : ',\n');
    }
    b.write('];\n');
    out['$outDir/guide_index_$lang.js'] = b.toString();
  }
  return out;
}

/// The paths among [expected] whose current content differs (the check).
List<String> staleOutputs(Map<String, String> expected, String? Function(String path) read) =>
    [for (final e in expected.entries) if (read(e.key) != e.value) e.key];

void main(List<String> args) {
  final check = args.contains('--check');
  var stale = false;
  Directory(outDir).createSync(recursive: true);
  for (final Family family in families) {
    for (final e in family.files.entries) {
      final source = File('docs/wiki/${e.value}');
      if (!source.existsSync()) continue;
      final html = renderPage(e.key, source.readAsStringSync(), book: family.name);
      final target = File('$outDir/${pageName(family.name, e.key)}');
      if (check) {
        if (!target.existsSync() || target.readAsStringSync() != html) {
          stderr.writeln('${target.path} is stale — run: dart run tool/build_guide_site.dart');
          stale = true;
        }
      } else {
        target.writeAsStringSync(html);
        stdout.writeln('wrote ${target.path}');
      }
    }
  }
  final indexes = buildIndexes();
  if (check) {
    final old = staleOutputs(indexes, (p) => File(p).existsSync() ? File(p).readAsStringSync() : null);
    for (final p in old) {
      stderr.writeln('$p is stale — run: dart run tool/build_guide_site.dart');
      stale = true;
    }
  } else {
    for (final e in indexes.entries) {
      File(e.key).writeAsStringSync(e.value);
      stdout.writeln('wrote ${e.key}');
    }
  }
  exitCode = stale ? 1 : 0;
}

/// Role chips carry the guide's own role words.
Map<String, String> _wordsFor(String lang) => switch (lang) {
      'fr' => {'all': 'Tout le monde', 'member': 'Membre', 'admin': 'Administrateur·rice', 'owner': 'Propriétaire', 'coowner': 'Copropriétaire', 'billing': 'Administrateur·rice facturation', 'operator': 'Opérateur·rice'},
      'de' => {'all': 'Alle', 'member': 'Mitglied', 'admin': 'Administrator:in', 'owner': 'Inhaber', 'coowner': 'Mitinhaber', 'billing': 'Abrechnungsadministrator:in', 'operator': 'Betreiber:in'},
      'es' => {'all': 'Todos', 'member': 'Miembro', 'admin': 'Administrador/a', 'owner': 'Propietario', 'coowner': 'Copropietario', 'billing': 'Administrador/a de facturación', 'operator': 'Operador/a'},
      'it' => {'all': 'Tutti', 'member': 'Membro', 'admin': 'Amministratore', 'owner': 'Proprietario', 'coowner': 'Comproprietario', 'billing': 'Amministratore fatturazione', 'operator': 'Operatore'},
      _ => {'all': 'Everyone', 'member': 'Member', 'admin': 'Administrator', 'owner': 'Owner', 'coowner': 'Co-owner', 'billing': 'Billing administrator', 'operator': 'Operator'},
    };
