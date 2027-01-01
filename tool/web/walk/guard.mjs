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
 * Refusals the app counts on in every journey: it asks, the server says no, and the app has its answer for that. Each
 * names the call and what the server says, so that another refusal of the same call stays a fault. An entry needs the
 * place in the app that handles it; a refusal that leaves a page empty or shows a message is not one of these.
 */
const NOT_A_MEMBER = 'not a member of the workspace';
const NOT_THE_CONFIGURER = 'only someone who configures this workspace sees how ready it is';
export const HANDLED = [
  // Who joined and waits to be let in has the business open and is no member yet. The app then takes the settings that
  // come with it (BundledFallbackSettingsSource in lib/core/settings/settings.dart); the page says that one waits.
  { status: 400, path: /\/rpc\/my_settings$/, says: NOT_A_MEMBER },
  // The page "Reserve" asks for every administrator how far the business is set up. One whose role does not configure it
  // is refused, and the page leaves the card out (getting_started_card.dart: "a refusal reads as no answer").
  { status: 400, path: /\/rpc\/workspace_setup_status$/, says: NOT_THE_CONFIGURER },
  { status: 400, path: /\/rpc\/workspace_readiness$/, says: NOT_THE_CONFIGURER },
];

/**
 * The faults among what a page met during one step: errors of the page, and server answers from 500 on or from 400 on
 * that neither the step announced nor the app counts on (HANDLED). [announced] is a list of {status, path, says}: the
 * path a regular expression, and says, where given, the whole message of the server. A call that was made to fail on
 * purpose (Person.meet) is none.
 */
export function faultsOf({ errors, calls }, announced = []) {
  const expected = (c) => [...HANDLED, ...announced]
    .some((a) => a.status === c.status && a.path.test(c.path) && (a.says == null || a.says === c.says));
  return [
    ...errors,
    ...calls.filter((c) => !c.staged && c.status >= 400 && !(c.status < 500 && expected(c)))
      .map((c) => c.method + ' ' + c.path + ' answered ' + c.status + (c.says ? ' "' + c.says + '"' : '')),
  ];
}

/** The message in [body], the answer of the server to a refused call; empty when it holds none. */
export function messageIn(body) {
  try { return String(JSON.parse(body).message ?? ''); } catch { return ''; }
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
 * The end of a journey as it is printed and kept: verdictOf its first failure, the step with what was expected and
 * seen, and what the measures of its forms (sizesVerdict) and the cost of its tasks (turnsVerdict) add: a fault of size
 * that no open issue names turns it red as well, however far the journey came, and so does a task that costs more or
 * less than written.
 */
export function endOf(journey, failures, sizes, forms, turns = { tasks: [], faults: [] }) {
  const verdict = verdictOf(journey, failures[0] ?? null);
  const wrong = [[sizes.faults.length + sizes.over.length, ' of size'], [turns.faults.length, ' of the cost of a task']]
    .filter(([count]) => count).map(([count, what]) => count + what);
  const { step = '', expected = '', seen = '' } = failures[0] ?? {};
  return {
    ...verdict,
    ...(wrong.length ? { red: true, word: 'FAIL', note: [verdict.note, ...wrong].filter(Boolean).join('; ') } : {}),
    // red for its steps, whatever the sizes and the costs say: the table tells them apart
    stepsRed: verdict.red, issue: journey.expectedToFail ?? null, step, expected, seen, sizes, forms, turns,
    later: failures.slice(1).map((f) => f.text),
  };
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
 * The words of the app: [arb] is its file for [language], English unless said, and the answer is t(key, {name: value}), with the placeholders, the
 * plural and the words that change with a choice ("kind, select") filled in. Without values the words stay as they are
 * written. The answer carries its language, for the words that are not in that file (own in ways.mjs).
 */
export function wordsFrom(arb, language = 'en') {
  const one = (n) => n === 1 || (language === 'fr' && n === 0); // in French nothing takes the form for one
  const words = (key, values = {}) => {
    if (typeof arb[key] !== 'string') throw new Error('the app has no words "' + key + '"');
    const names = Object.entries(values);
    if (!names.length) return arb[key];
    const plural = arb[key].replace(/\{(\w+), plural,((?:\s*(?:=\d+|zero|one|two|few|many|other)\{(?:[^{}]|\{\w+\})*\})+)\s*\}/g, (all, name, forms) => {
      if (!(name in values)) return all;
      const said = Object.fromEntries([...forms.matchAll(/(=\d+|\w+)\{((?:[^{}]|\{\w+\})*)\}/g)].map((m) => [m[1], m[2]]));
      const n = Number(values[name]);
      return said['=' + n] ?? (one(n) ? said.one : undefined) ?? said.other;
    });
    // each choice may hold a plural of its own, so by now its words have no braces but those of the placeholders
    const chosen = plural.replace(/\{(\w+), select,((?:\s*\w+\{(?:[^{}]|\{\w+\})*\})+)\s*\}/g, (all, name, forms) => {
      if (!(name in values)) return all;
      const said = Object.fromEntries([...forms.matchAll(/(\w+)\{((?:[^{}]|\{\w+\})*)\}/g)].map((m) => [m[1], m[2]]));
      return said[values[name]] ?? said.other;
    });
    return names.reduce((s, [k, v]) => s.replaceAll('{' + k + '}', v), chosen);
  };
  return Object.assign(words, { language });
}

/** The first words of [words] that no value changes: "open of" in "open of {total} · due {date}". */
export function fixedWords(words) {
  return words.split(/\{\w+\}/).map((s) => s.trim()).find((s) => /\p{L}/u.test(s));
}
