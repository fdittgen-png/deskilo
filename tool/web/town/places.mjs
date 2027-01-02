// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a business: its floors, the rooms on them and the desks with one seat each, drawn in the editor of the
// app. "places" of its outfit in the plan say them:
//
//   {"places": [{"floor": "Floor 1", "rooms": [{"name": "Workshop", "desks": ["Desk 1", "Desk 2"]}, {"name": "Hall", "whole": true}]}]}
//
// A room that is "whole" is booked as one. How the drawing is cut up: the rooms stand side by side, the desks of a room in rows.
import { SAVE } from '../walk/ways.mjs';

/** The part of [box] for the [nth] of [count] things in rows of [columns], with a margin around each: {x, y, width, height}. */
export function partOf(box, nth, count, columns) {
  const rows = Math.ceil(count / columns);
  const width = box.width / columns, height = box.height / rows;
  return {
    x: box.x + (nth % columns) * width + width / 4, y: box.y + Math.floor(nth / columns) * height + height / 4,
    width: width / 2, height: height / 2,
  };
}

/** Whether the middle of [box] lies in [room]. */
export const isIn = (box, room) => {
  const x = box.x + box.width / 2, y = box.y + box.height / 2;
  return x > room.x && x < room.x + room.width && y > room.y && y < room.y + room.height;
};

/** Where the drawing shows [name] to [person], every box of it: a floor has a "Seat 1" at each of its desks. */
const boxesOf = (person, name) => person.page.evaluate((asked) => {
  const says = (e) => (e.getAttribute('aria-label') || e.textContent || '').trim();
  return [...document.querySelectorAll('[id^="flt-semantic-node-"]')].filter((e) => says(e) === asked).map((e) => {
    const { x, y, width, height } = e.getBoundingClientRect();
    return { x, y, width, height };
  });
}, name);

/** Waits until the drawing shows [name] to [person], within [room] where one is given, and says where; null after [tries]. */
async function shown(person, name, { room, tries = 40 } = {}) {
  const find = async () => (await boxesOf(person, name)).find((box) => !room || isIn(box, room)) ?? null;
  for (let i = 0; i < tries; i++) {
    await person.app.idle();
    if (await find()) { await person.app.sleep(400); return find(); } // the drawing may still find its size
    await person.app.sleep(250);
  }
  return null;
}

/** Holds the button of the mouse of [person] down on the way from the one corner of [box] to the other: a drag, or a press where it has no size. */
async function draw(person, { x, y, width = 0, height = 0 }) {
  const { mouse } = person.page;
  await mouse.move(x, y);
  await mouse.down();
  // Flutter waits for 200 ms whether a press on something with a name becomes a click, and only then lets it be a drag.
  await person.app.sleep(300);
  if (width) for (let i = 1; i <= 8; i++) await mouse.move(x + (width * i) / 8, y + (height * i) / 8);
  await person.app.sleep(100);
  await mouse.up();
  await person.app.idle();
}

/** Takes the tool called [tool]; the one in hand is put down first, because a second press on it would do that. */
async function take(app, t, tool) {
  if (await app.has(t('commonDone'))) await app.tap(t('commonDone'), { exact: true });
  await app.idle();
  await app.tap(tool, { exact: true });
  await app.idle();
  await app.sleep(400);
}

/** Opens the drawing of the floor called [floor], through the setup guide; a floor that is missing is added. */
async function openFloor(app, t, page, floor) {
  await page.goto(page.url().split('#')[0] + '#/setup/step/places'); // the address of the step, as a person has it in their history
  await app.see(t('setupPlacesOpenEditor'), { timeout: 60000 });
  await app.tap(t('setupPlacesOpenEditor'));
  await app.see(t('editorAddLevel'));
  await app.idle();
  if (!await app.has(floor)) {
    await app.tap(t('editorAddLevel'));
    await app.fill(t('editorLevelNameLabel'), floor);
    await app.tap(SAVE);
    await app.see(floor);
    await app.idle();
  }
  await app.tap(floor);
  await app.see(t('editorCanvasSemantics'));
  await app.idle();
  await app.sleep(800);
}

/** Changes what the drawing shows as [shownAs]: its name to [name], or that it is booked [whole]. */
async function change(person, t, shownAs, { name, label, whole }) {
  const { app } = person;
  if (await app.has(t('commonDone'))) await app.tap(t('commonDone'), { exact: true });
  await app.idle();
  await app.tap(shownAs, { exact: true });
  await app.tap(t('editorProperties'));
  await app.idle();
  if (name) await app.fill(label, name);
  if (whole) await app.set(t('editorBookableAsWhole'), true);
  await app.tap(SAVE);
  await app.idle();
  if (await app.has(t('commonClose'))) await app.tap(t('commonClose'), { exact: true });
  await app.idle();
}

/** Where a further room has space: beside [last], after the drawing is made small enough; without one, in the middle of the free floor. */
async function besides(person, t, last) {
  const { app } = person;
  const [floor] = await boxesOf(person, t('editorCanvasSemantics'));
  if (!last) return { x: floor.x + 60, y: floor.y + 60, width: floor.width * 0.55, height: floor.height * 0.55 };
  for (let i = 0; i < 12; i++) {
    const box = await shown(person, last);
    if (box.x + box.width * 2.2 < 1330) return { ...box, x: box.x + box.width * 1.1 };
    await app.tap(t('a11yZoomOut'));
    await app.sleep(300);
  }
  throw new Error('no space beside "' + last + '"');
}

/** Draws the places of [plan] on its floors, through [person], who owns it and stands in it. What is there already is left alone. */
export async function drawPlaces({ book, t }, person, plan) {
  const { app, page } = person;
  for (const { floor, rooms } of plan.outfit?.places ?? []) {
    const id = plan.id + '/place/' + floor;
    if (book.of(id)?.state === 'done') continue;
    await person.step('opens the drawing of "' + floor + '"', () => openFloor(app, t, page, floor));
    for (const [nth, { name, desks = [], whole }] of rooms.entries()) {
      await person.step('draws "' + name + '" with ' + desks.length + ' desks', async () => {
        if (!await shown(person, name, { tries: 2 })) {
          // the tool first: whoever takes one up or puts it down sees the whole floor again, whatever the size was
          await take(app, t, t('editorToolOffice'));
          await draw(person, await besides(person, t, rooms[nth - 1]?.name));
          await app.fill(t('editorOfficeNameLabel'), name);
          await app.tap(SAVE);
          if (!await shown(person, name)) throw new Error('the drawing does not show "' + name + '"');
        }
        if (whole) await change(person, t, name, { whole });
        for (const [i, desk] of desks.entries()) {
          if (await shown(person, desk, { tries: 2 })) continue;
          const given = t('editorDeskNameNumbered', { number: i + 1 });
          await take(app, t, t('editorToolDesk'));
          await draw(person, partOf(await shown(person, name), i, desks.length, Math.min(3, desks.length)));
          if (!await shown(person, given)) throw new Error('the drawing does not show "' + given + '"');
          if (given !== desk) await change(person, t, given, { name: desk, label: t('editorDeskNameLabel') });
        }
        const seat = t('editorSeatNameNumbered', { number: 1 });
        for (const desk of desks) {
          const table = await shown(person, desk);
          if (await shown(person, seat, { room: table, tries: 1 })) continue;
          await take(app, t, t('editorToolSeat'));
          await draw(person, { x: table.x + table.width / 2, y: table.y + table.height / 2 });
          if (!await shown(person, seat, { room: table })) throw new Error('"' + desk + '" has no seat');
        }
      });
    }
    book.write(id, { state: 'done', gave: { rooms: rooms.length } });
  }
}
