// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a run does when it is told to stop, which is how the time limit around it ends it: the journey under way fails
// with a reason of its own, and the run still says how it ended.

/**
 * Listens for the order to stop. [is] says whether it came; [came] fails once it does, so that a journey can be raced
 * against it.
 */
export function timeUp(on = process) {
  const end = { is: false };
  end.came = new Promise((_, stop) => {
    on.once('SIGTERM', () => {
      end.is = true;
      stop(new Error('the time of this run is over'));
    });
  });
  end.came.catch(() => {}); // it may come while nothing waits for it
  return end;
}

/** Waits for [work], but no longer than [ms] and without its failure: what is only kept for a look later. */
export async function within(ms, work) {
  let timer;
  const over = new Promise((done) => { timer = setTimeout(done, ms); });
  await Promise.race([work.catch(() => {}), over]);
  clearTimeout(timer);
}
