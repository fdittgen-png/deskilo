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
