# The walk through the test businesses

Test businesses trade in the built web app against a local database. Every figure is compared with one worked out by
hand. It never runs against another server than this machine: it makes accounts and businesses.

```
supabase start                                       # the local database, with every migration
docker exec -i supabase_db_deskilo psql -U postgres < scripts/calls_nobody.sql   # it sends nothing to a real server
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
- The forms of a journey are measured at 390x844, 768x1024 and 1440x900 (`sizes.mjs`): no control outside the window,
  nothing that scrolls sideways, the button within reach, at 390 every control at least 44 pixels wide and high, and what
  was typed still there at the end. A control that a list cuts at its edge is measured after scrolling on.
- That happens in a second window of the same person, which fills the form in and never presses its button. The journey's
  own window keeps its size: a form that has been through other sizes may no longer save, and all that comes after it
  would stay unseen. The second one says it is a tablet: the app makes its buttons smaller on a computer, however narrow
  the window.
- A fault of size does not stop the journey, but it turns it red, and so does a form that cannot be opened or measured.
  One with an open issue is listed in `KNOWN`.
- A failed journey leaves in `build/walk/<journey>/`: `failure.txt` (person, step, reason, the words each page showed
  at that moment, without what stood in its fields, and the buttons and fields it held out of view) and per person a picture, the
  server calls with their times, and a trace; the second window of a person is "<person>-tablet": `npx --prefix tool/web playwright show-trace <file>`.
- `--go-on` takes the next steps after one that failed and reports each (`failure-2.txt`, ...). It is for journeys that no
  longer fit the app: one run then shows more than the first difference. The verdict stays that of the first failure.
- Every night `.github/workflows/browser-walk.yml` walks all journeys, each in a job of its own, a red one twice; the summary
  of the run has a line for each (`summary.mjs`). Started by hand it takes the names of journeys, and walks only those. A new file in `journeys/` is in it without another change.
- After each journey `scripts/links_of_a_business.py` looks at the database it filled: a row that belongs to a record of
  another business makes the night red, also when the second walk is well.
- That summary also counts the calls to the server (`calls.mjs`): how many, which took the longest in all, and which one the
  server stopped at its time limit. Compare two nights with it before and after a change that is meant to save calls.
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
    const type = (app) => app.fill('Name', 'Ada');
    await seller.measure('Booking', { fill: type, button: 'Book' });  // its sizes; saves nothing
    await seller.step('books a taken seat', async (app) => {
      await type(app);
      await app.tap('Book');
    }, { announce: [{ status: 400, path: /rpc\/book/ }] });  // a refusal the step is about
    await buyer.expectAmount('Total', 373680);  // cents, worked out by hand, never read from the app
  },
};
```

To see what the app does when the server fails, a step asks for it: `const away = await seller.meet(/rpc\/save$/, { status:
503 })` refuses that call, `{ late: 30000 }` answers it 30 seconds late, `{ lost: true }` lets the server do its work and breaks the
connection before the answer, and `await away.over()` ends it. Only these calls are no fault of the step (`journeys/trouble.mjs`).

- `measure` starts from the front door of the app, so `fill` opens the page of the form first. Take it before the step
  that saves the form, and use the same function in both.
- `t(key, {name: value})` gives the English words of the app (`lib/l10n/app_en.arb`).
- A control that cannot be found has no accessible name. That is a fault of the app: file it, add no test id.
- A journey with `language: 'fr'` is walked in the French app: `t` gives its French words, amounts are read as it writes them
  (1 330,80 €), and `own(t, 'save')` of `ways.mjs` is the word Flutter brings itself.
- `chooseDay(person, t, '2027-02-01')` of `ways.mjs` puts the business at a day on its settings page and waits until it is
  there. From then on `invoiceNumber(1, t)`, `nameColumns` and `clock(undefined, t.day)` go by that day. A journey without it
  is at the real day.
- A long journey keeps its pieces in a folder of its own beside `journeys/`, as `french/` does: every file in `journeys/` is walked.
- `t` also fills in a plural: `t('deskCustomersSessionsLeft', { name: 'Pass', left: 9 })`.
- A button that asks for a file gets one with `app.upload(t('takeOnChoose'), 'items.csv', text, { under: t('takeOnKindItems') })`:
  a table as text. `under` names the heading of the card whose button is meant, where several cards have the same one.
- `t` picks the words of a choice as well: `t('takeOnShow', { kind: 'items' })`.
- `ways.mjs` holds the ways several journeys take: signing in, creating a business, the menu, switching a feature on, adding
  a customer, a supplier or an item.
- A journey repairs nothing it finds. One that fails for an open issue carries `expectedToFail: <issue number>` and
  `failsAt: '<words of the step>'`: it does not turn the run red, unless another step fails or it passes. Then the mark
  goes.

## Count what a task costs

`task` holds the steps of one task, named in the words of the person who does it, and counts what they ask of that person:
fields typed in, choices from a list, every other press, and the pages and sheets that open on the way. Tab counts for
nothing.

```js
await buyer.step('goes to the orders', (app) => open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle')));
await buyer.task('The goods arrived.', async () => {
  await buyer.step('records the delivery', async (app) => {
    await app.tap(t('purchaseOrderReceive'));
    await app.tap(t('purchaseOrderReceiveSubmit'));
  });
});
```

- A task begins on the page it is about. The way through the menu to that page is not part of it, and neither is what has to
  be there first (a supplier, an item).
- `task_costs.json` holds what each step of a task may cost, and its aim: what the task is to cost one day. The summary of a
  run has a table with both.
- A task that costs more turns the journey red, and the report names the step that asks for more. One that costs less is red as
  well, until the lower number is written down: what was won is not lost again. The report prints the entry to write, also
  for a new task. Its aim is written by hand.
- A task in which a step failed is told, not judged.
- A sheet is what a screen reader is told is a dialog; an open list of choices is none.
