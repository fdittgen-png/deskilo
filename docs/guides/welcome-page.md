# The welcome page

`web/welcome/` is DesKilo's home page: what the app is, why a community
would choose it, and how to start — on the reference server or on a server
of one's own (#2390). It is published with the web app at
<https://fdittgen-png.github.io/deskilo/welcome/> and linked from the README.

## What is in the folder

| File | What it holds |
|---|---|
| `index.html` | The page, with its English text. Every translatable element carries `data-i18n` (text), `data-i18n-html`, `data-i18n-alt` or `data-i18n-aria`. |
| `i18n.js` | French, German, Spanish and Italian, plus the few strings the script writes itself (`en`). |
| `welcome.css` | Layout, light and dark themes, animations. A visitor whose system asks for less motion (`prefers-reduced-motion`) gets the page still, with a "Play the animations" button on the orbit. |
| `welcome.js` | Language choice (`?lang=`, then the visitor's last choice, then the browser), theme toggle, reveal-on-scroll, the hero and tour screens, the floor plan you can book on, the orbit (`#orbit`: the kinds of business turn around Me on an ellipse, placed by the script from the size of the stage; the tile at the front writes its line into the note beside the phone, and a click brings a tile to the front), the examples of business (`#xcards`: four cards, the open one wide; all open without the script), the parts of Me (`#me-pick`), and the guide links: `.guide-link` opens the user guide and `.setup-guide-link` the setup guide in the page's language. |
| `img/` | Screenshots per language (`<shot>.<lang>.webp`), the floor-plan photo, the icons and the share image `og.jpg`. |

The page loads nothing from another site: no fonts, no analytics, no
CDN. Its Content-Security-Policy allows only its own files, so an inline
`<script>`, `style="…"` or `onclick="…"` would be blocked in production.
`test/lint/welcome_page_test.dart` refuses all three, and checks that every
key is translated into every language and every screenshot exists in all
five.

## Changing the text

1. Edit the English in `index.html`. A new element gets a new key.
2. Add the key to the `fr`, `de`, `es` and `it` blocks of `i18n.js`.
3. Run `flutter test test/lint/welcome_page_test.dart`.

Every claim must be true of master. Before writing that the app does
something, find the screen or the ARB string that does it.

## Keeping the promises honest

The page says only what the guide documents (#2400):

- **Invoicing** names its scope (the United Kingdom, Switzerland, Canada and most countries of the European Union: the others wait for their
  national platform; reverse charge, export and exempt cases with the accountant)
  and links `guide/<lang>.html#user.invoicing.scope`. When that scope changes, change both together.
- **Messages**: only the people in a conversation can open it in the app; they are not end-to-end encrypted.
- **Accounts**: one account per server; spaces on other servers ask for a sign-in there.
- **Comparison**: ways of working (provider-run service, spreadsheet + chat), never named or unnamed products' features.
- **Hosting and prices**: the page has no Pricing section since December 2026 (owner's decision). `h1.p` and `q1.a` still say until when the author's hosting is free and from how many subscribers it is paid, without amounts; keep those dates equal to the README cost paragraph and the `fastlane/metadata` listings.

A link with `class="guide-link"` or `"setup-guide-link"` and a `data-anchor` follows the reader's language and
keeps the anchor. The demo buttons open `#/demo` (the older `#/auth?demo=1` still works). The pause buttons (`.motion-btn`) stop everything that
moves on its own and remember it (`deskilo.welcome.still`: `1` still, `0` moving). With nothing remembered, the page
moves unless the system asks for less motion. An entrance animation must be listed in the
`:root.still … { animation: none }` rule of `welcome.css`, or its element waits invisible at its first frame.

## What is planned, and what is drawn

The page shows what the app does not do yet in one way only, a drawing, and says so under it:

- **A drawing.** The app windows in `#businesses` and `#me` (`.win`) are HTML, not captures: they show the
  screen as the open version 3 issues describe it, their caption (`biz.cap`, `me.cap`) says so, and amber
  (`.pill.new`) marks what is new. A capture comes from the guides and carries `data-shot`; a drawing never does.
- **The orbit** shows only what Me holds on master: a class, a desk, an invoice to pay, a message, a
  request. Its seven tiles are the kinds of business the app has, named as the app names them
  (`discoveryKind*` in the ARB files).
- **The four cards** of `#businesses` are examples, and the heading and the moving row of names say that
  there are more. A sentence that claims a version 3 feature as present does not belong on the page.

When a version 3 item lands on master, take the amber off its drawing. The businesses and people in the
drawings (Willow Yoga, North Desk, Green Corner, Sam Yoga, Sam) are invented.

The page is meant to be looked at, not read: one sentence per section, the detail behind a choice the
visitor makes (a tile, a card, a part of Me). Before adding a paragraph, look for the screen that says it.

## Colours

Every colour of the page comes from the red of the app icon (`--logo`, `#d32f2f`). `welcome.css` declares
three families at its top, set in OKLCH so they weigh the same next to each other: the red of the icon, a
green that keeps the hue of the forest sections, and a golden yellow. Each family has a colour for text and
line work (`--green`, `--amber`, `--red`), a fill with the colour of what stands on it (`--green-fill` and
`--on-green`, and so on), a wash (`--green-soft`) and a light step for tiles and for anything that stands on
the forest (`--green-light`). The dark theme and the forest sections (`.night`) redeclare the same names.

- **Red is DesKilo itself**: the logo, the mark above a heading, the line under the current chapter, the
  place that is yours on the plan (as "Mine" is red in the app).
- **Green is where you act**: buttons, links, what is free on the plan.
- **Yellow is what waits for you**: counts, what is new in a drawing (`.pill.new`), a checked-in place.

A rule takes a colour by its name, never by a new hex value, and no gradient runs from one family into
another. The seven tiles of the orbit take their tone from the three families and the sand of the paper
(`.t-red`, `.t-red-2`, `.t-yellow`, `.t-yellow-2`, `.t-green`, `.t-green-2`, `.t-sand`). The blue of a
reserved place is the one exception: it is the colour the app gives it, and `try.sub` names it. The
neighbourhood drawing of the first screen carries its colours as attributes, taken from the same families.

## The countdown to the public beta

The block under the buttons of the first screen (`#launch`) counts the days to
the date in its `data-launch` attribute (`2027-03-29`). Nobody updates it:
`welcome.js` reads the day from the server's clock (the `Date` header of a
`HEAD` request to the page, which is why the page's policy says
`connect-src 'self'`), counts in Paris time, falls back to the visitor's clock
when the server cannot be asked, and re-counts every minute so a page left open
over midnight moves on. From the date on it says the public beta is open. To
move the date, change the attribute; to retire the block, remove it with its
`launch.*` keys in all five languages.

## Changing the screenshots

The screenshots are the user and setup guides' captures of the demo
workspace *Atelier du Marché*, in which every person and figure is
invented. After the guide screenshots are regenerated, run:

```
tool/welcome_media.sh
```

It converts the newest capture of each shot, in each language, to WebP
(`cwebp` is required). To show another screen, add its guide name to the
list in the script and a `data-shot` image to the page; the lint test
keeps the two lists equal. A user-guide shot drops its `user-` prefix on
the page (`user-reserve-hub` becomes `reserve-hub`); a setup-guide shot
keeps its `setup-` prefix (`setup-before-template`). A screen the guides
do not photograph yet is added to the guide first, so the page never
shows a capture that only it has.

## Publishing

The folder ships inside the web build, so the next dispatch of
`web.yml -f deploy=true` publishes it. Merging alone publishes nothing.

## Hosting it somewhere else

Copy `web/welcome/` to any static web server as it is. The links to the
app, the guides, the setup questionnaire and GitHub are absolute, so they
keep working from another host. Change two things on the copy:

- `<link rel="canonical">` and the `og:url` / `og:image` addresses in
  `index.html`, to the new address;
- the Content-Security-Policy, only if that server adds its own headers.
