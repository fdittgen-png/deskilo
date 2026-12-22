// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the walk decides without a browser: which server it may touch, and which answers of a server are faults.

/** Throws unless [url] is a server of this machine. The walk makes accounts and businesses: never anywhere else. */
export function assertLocal(url) {
  let parsed;
  try { parsed = new URL(url); } catch { throw new Error('refused: "' + url + '" is not an address'); }
  const local = ['127.0.0.1', 'localhost'].includes(parsed.hostname);
  if (!local || !['http:', 'https:'].includes(parsed.protocol) || parsed.username || parsed.password) {
    throw new Error('refused: ' + parsed.host + ' is not this machine; the walk runs only against a local server');
  }
  return url.replace(/\/+$/, '');
}

/** The values of "supabase status -o env" that the walk needs. */
export function stackOf(status) {
  const value = (name) => new RegExp('^' + name + '="(.*)"$', 'm').exec(status)?.[1];
  const stack = { api: value('API_URL'), anon: value('ANON_KEY'), service: value('SERVICE_ROLE_KEY') };
  for (const [name, found] of Object.entries(stack)) {
    if (!found) throw new Error('supabase status names no ' + name + ': is the local stack running?');
  }
  return stack;
}

/**
 * The faults among what a page met during one step: errors of the page, and server answers from 500 on or from 400 on
 * that the step did not announce. [announced] is a list of {status, path}, the path a regular expression.
 */
export function faultsOf({ errors, calls }, announced = []) {
  const expected = (c) => announced.some((a) => a.status === c.status && a.path.test(c.path));
  return [
    ...errors,
    ...calls.filter((c) => c.status >= 400 && !(c.status < 500 && expected(c)))
      .map((c) => c.method + ' ' + c.path + ' answered ' + c.status),
  ];
}

/**
 * What the end of a journey means: whether it turns the run [red], and the [word] and [note] of its line. [failure] is
 * null or {step, text}; a failure without a step is one of the walk itself. A journey marked with expectedToFail, the
 * number of an open issue, is red when it passes, so that the mark goes with the fault; with failsAt, the words of a
 * step, it is also red when another step fails, so that the mark hides nothing else.
 */
export function verdictOf({ expectedToFail, failsAt }, failure) {
  if (!expectedToFail) return failure ? { red: true, word: 'FAIL', note: failure.text } : { red: false, word: 'ok  ', note: '' };
  const mark = 'issue ' + expectedToFail;
  if (!failure) return { red: true, word: 'FAIL', note: 'passes, but is marked to fail for ' + mark + ': take the mark off' };
  if (!failure.step || (failsAt && failsAt !== failure.step)) {
    return { red: true, word: 'FAIL', note: failure.text + ' (not what ' + mark + ' is about)' };
  }
  return { red: false, word: 'open', note: mark + ': ' + failure.text };
}

/**
 * The report of a failed journey: the reason, then for each person the words their page showed at that moment and the
 * [unseen] buttons and fields it held besides, covered or further down.
 */
export function failureReport(journey, reason, pages) {
  const list = (lines) => lines.map((line) => '  ' + line + '\n').join('');
  const said = pages.map(({ who, words, unseen = [] }) =>
    '\nThe page of ' + who + ' says:\n' + (list(words) || '  (nothing)\n') + (unseen.length ? 'and holds, not in view:\n' + list(unseen) : ''));
  return journey + ': ' + reason + '\n' + said.join('');
}

/**
 * The words of the app: [arb] is its English file, and the answer is t(key, {name: value}), with the placeholders and
 * the plural filled in. Without values the words stay as they are written.
 */
export function wordsFrom(arb) {
  return (key, values = {}) => {
    if (typeof arb[key] !== 'string') throw new Error('the app has no words "' + key + '"');
    const names = Object.entries(values);
    if (!names.length) return arb[key];
    const plural = arb[key].replace(/\{(\w+), plural,((?:\s*(?:=\d+|zero|one|two|few|many|other)\{(?:[^{}]|\{\w+\})*\})+)\s*\}/g, (all, name, forms) => {
      if (!(name in values)) return all;
      const said = Object.fromEntries([...forms.matchAll(/(=\d+|\w+)\{((?:[^{}]|\{\w+\})*)\}/g)].map((m) => [m[1], m[2]]));
      const n = Number(values[name]);
      return said['=' + n] ?? (n === 1 ? said.one : undefined) ?? said.other;
    });
    return names.reduce((s, [k, v]) => s.replaceAll('{' + k + '}', v), plural);
  };
}

/** The first words of [words] that no value changes: "open of" in "open of {total} · due {date}". */
export function fixedWords(words) {
  return words.split(/\{\w+\}/).map((s) => s.trim()).find((s) => /\p{L}/u.test(s));
}
