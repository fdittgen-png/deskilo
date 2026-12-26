# The web app in Obscura

[Obscura](https://github.com/h4ckf0r0day/obscura) (Apache-2.0) is one headless browser program with an MCP server of its
own. `.mcp.json` declares it as `obscura`, so an assistant can look at the web app on a machine without Chrome or Edge.
The first start fetches the pinned release (about 70 MB) into `~/.cache/deskilo/obscura/` and compares its checksum.

```
node tool/web/obscura/mcp.mjs --install                                     # optional: fetch the browser beforehand
flutter build web --release --no-web-resources-cdn --pwa-strategy=none
node tool/web/obscura/serve.mjs                                             # serves build/web, prints the address
```

Then, with the tools of the MCP server:

1. `browser_navigate` to `http://127.0.0.1:8099/#/demo` (the Demo needs no account and no server).
2. `browser_evaluate` with `timeoutMs: 45000` and one of the calls below. Each waits until the app has settled and answers
   its address; one that finds nothing lists what is there.
3. `browser_snapshot` for the words and controls, `browser_screenshot` for the picture, `browser_console_messages` for errors.

| Call | Does |
|---|---|
| `desk.ready()` | waits for the app and has it say what it draws; first after every load |
| `desk.tap('Members')` | presses the control that says so |
| `desk.fill('Search', 'Bruno')` | types into the field called so |
| `desk.settle()` | waits only |

## Why the app needs serve.mjs

Obscura 0.2.9 alone does not start a Flutter app: its `OffscreenCanvas` takes no event listeners, `createImageBitmap` of a
canvas is empty and there is no `bitmaprenderer` context. `page.js` fills these in, and `serve.mjs` puts it into the page
on the way out. The build and the product stay as they are. So a **deployed** site shows only "DesKilo could not start." in
Obscura; its plain pages (`product.html`, `privacy.html`) work anywhere.

## What it is not for

- **A gate or a guide picture.** The walk, the smoke tests and the guide screenshots stay on Playwright's Chromium: they
  need its traces, its service workers and the drawing people really see. In Obscura, photos such as avatars stay blank.
- **Clicks with `browser_click` on something slow.** Outside `browser_evaluate` Obscura stops a script after 5.5 seconds, for
  good, and entering the Demo takes longer. The page then stands still: navigate again, and use `desk.tap`.
- **Saving memory against headless Chromium.** With the Demo open it held about 770 MB, Playwright's headless Chromium
  about 690 MB (Linux, 26 December 2026). What it saves is the installation of a browser.

## A new version

Change `VERSION` and the checksums in `mcp.mjs` (from `SHA256SUMS` of the release), run `node tool/web/obscura/obscura_test.mjs`,
then walk the four calls above through the Demo. `page.js` steps aside by itself once `OffscreenCanvas` takes listeners;
check then that the other two gaps are closed as well.
