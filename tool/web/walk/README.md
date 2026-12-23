# The walk through the test businesses

Test businesses trade in the built web app against a local database. Every figure is compared with one worked out by
hand. It never runs against another server than this machine: it makes accounts and businesses.

```
supabase start                                       # the local database, with every migration
flutter build web --release --no-web-resources-cdn   # the app; it takes its server from the browser's storage
npm ci --prefix tool/web                             # Playwright, at the pinned version
npx --prefix tool/web playwright install chromium    # or BROWSER_EXECUTABLE=<a Chrome that is installed>
node tool/web/walk/run.mjs                           # every journey; --only start for one
```

- After every step the runner fails on an error of the page or its console, on a server answer from 500 on, on an
  answer from 400 on that the step did not announce, and on a spinner that is left after 10 seconds. The few refusals
  the app itself counts on are listed in `guard.mjs` (`HANDLED`), each with the server's message and the reason.
- The local stack has no live updates (`supabase/config.toml`), so the app's refused connection for them is no fault there.
  A journey is told (`live`): what another person does then shows after a reload. To see it arrive by itself, start the
  stack with `enabled = true` under `[realtime]`, and leave that change out of the commit.
- Every form a journey fills in is measured at 390x844, 768x1024 and 1440x900 before its button is pressed
  (`sizes.mjs`): no control outside the window, nothing that scrolls sideways, the button within reach, at 390 every
  control at least 44 pixels wide and high, and what was typed still there at the end. The journey does nothing for it.
  A fault of size does not stop the journey, but it turns it red; one with an open issue is listed in `KNOWN`. For the
  44 pixels the browser says it is a tablet: the app makes its buttons smaller on a computer, however narrow the window.
- A failed journey leaves in `build/walk/<journey>/`: `failure.txt` (person, step, reason, the words each page showed
  at that moment, without what stood in its fields, and the buttons and fields it held out of view) and per person a picture, the
  server calls with their times, and a trace: `npx --prefix tool/web playwright show-trace <file>`.
- `--go-on` takes the next steps after one that failed and reports each (`failure-2.txt`, ...). It is for journeys that no
  longer fit the app: one run then shows more than the first difference. The verdict stays that of the first failure.
- Every night `.github/workflows/browser-walk.yml` walks all journeys, each in a job of its own, a red one twice; the summary
  of the run has a line for each (`summary.mjs`). A new file in `journeys/` is in it without another change.
- `node tool/web/walk/run_test.mjs` tests the runner itself, without a browser; the lint tests run it.

## Add a journey

One file in `journeys/`, named like the journey. Each person has an account and a browser of their own.

```js
export default {
  name: 'example',
  people: ['seller', 'buyer'],
  async run({ seller, buyer, t }) {
    await seller.step('opens the overview', async (app) => {
      await app.tap(t('overviewTitle'));        // a control, by the words on it
      await app.see(t('overviewNeedsAttention'));
    });
    await seller.step('books a taken seat', async (app) => {
      await app.tap('Book');
    }, { announce: [{ status: 400, path: /rpc\/book/ }] });  // a refusal the step is about
    await buyer.expectAmount('Total', 373680);  // cents, worked out by hand, never read from the app
  },
};
```

To see what the app does when the server fails, a step asks for it: `const away = await seller.meet(/rpc\/save$/, { status:
503 })` refuses that call, `{ late: 30000 }` answers it 30 seconds late, and `await away.over()` ends it. Only these calls
are no fault of the step (`journeys/trouble.mjs`).

- `t(key, {name: value})` gives the English words of the app (`lib/l10n/app_en.arb`).
- A control that cannot be found has no accessible name. That is a fault of the app: file it, add no test id.
- `t` also fills in a plural: `t('deskCustomersSessionsLeft', { name: 'Pass', left: 9 })`.
- `ways.mjs` holds the ways several journeys take: signing in, creating a business, the menu, switching a feature on.
- A journey repairs nothing it finds. One that fails for an open issue carries `expectedToFail: <issue number>` and
  `failsAt: '<words of the step>'`: it does not turn the run red, unless another step fails or it passes. Then the mark
  goes.
