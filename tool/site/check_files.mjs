// SPDX-License-Identifier: AGPL-3.0-or-later
// Asks a site for every file of its list and compares what it answers with what was built:
// the SHA-256 and the size in FILES.txt, which tool/site/build_site.mjs writes. No dependencies.
//
//   node tool/site/check_files.mjs --base https://www.example.com --list FILES.txt --note BUILD.txt
//
//   --base URL    where the site lives, without /app/
//   --list FILE   the list of the served files
//   --note FILE   BUILD.txt, whose line "files:" names the digest of that list (may be left out)
//   --at-once N   how many files are asked for at the same time (default 32)
//
// It looks at every file before it ends. Exit 0: all are the built ones; 1: a file is missing
// or another one, or the list is not the one of the build; 2: a wrong call, nothing was asked.
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {Agent as HttpAgent, get as httpGet} from 'node:http';
import {Agent as HttpsAgent, get as httpsGet} from 'node:https';
import {setTimeout as sleep} from 'node:timers/promises';
import {option} from '../web/build_layout.mjs';

/// How long the site may be silent in the middle of an answer, in milliseconds.
const patience = 30000;

/// A host counts requests and answers 429 for a while when they are too many. How long to rest when it does not say it,
/// the longest rest it may ask for, both in seconds, and how often one file is asked for again.
const usualRest = 60, longestRest = 300, mostRests = 10;

/// The site asked for a rest of [seconds]: that says nothing about the file.
class RestAsked extends Error {
  constructor(seconds) {
    super(`the site asks for a rest of ${seconds} s`);
    this.seconds = seconds;
  }
}

/// A reason to stop before anything is asked: a wrong call.
class UsageError extends Error {}

/// What this run works with, from the command line [args].
function settings(args) {
  const base = option(args, '--base', '').replace(/\/+$/, '');
  const list = option(args, '--list');
  if (!/^https?:\/\/[^/\s]/.test(base) || !list) {
    throw new UsageError('usage: check_files.mjs --base http(s)://HOST --list FILES.txt [--note BUILD.txt] [--at-once N]');
  }
  const atOnce = option(args, '--at-once', '32');
  if (!/^[1-9]\d{0,2}$/.test(atOnce)) throw new UsageError(`--at-once takes a number from 1 to 999; got '${atOnce}'`);
  return {base, list, note: option(args, '--note'), atOnce: Number(atOnce)};
}

/// The files the text [list] names, each with its path, size and digest.
function listed(list) {
  const files = list.split('\n').slice(0, -1).map((line) => {
    const [, digest, size, path] = /^([0-9a-f]{64})  (\d+)  (.+)$/.exec(line) ?? [];
    // The list may come from a server: a path of it never leads out of the site.
    if (!path || path.startsWith('/') || path.split('/').includes('..')) {
      throw new Error(`not a list of files: '${line.slice(0, 200)}'`);
    }
    return {digest, size: Number(size), path};
  });
  if (!files.length) throw new Error('not a list of files: it is empty');
  return files;
}

/// The address of [path] below the site. The program and the files beside its entry page are
/// served under /app/, the folders of the pages at the root; a cache on the way knows a file by
/// its address, so each is asked for where a browser asks for it.
const addressOf = (path) => (/^(b\/|[^/]+$)/.test(path) ? '/app/' : '/') + path.split('/').map(encodeURIComponent).join('/');

/// What is wrong with the answer to [url] for a file of [size] bytes with the [digest];
/// nothing when it is the built one. Fails when no whole answer came or the site asked for a rest.
function faultOf(url, {size, digest}, agent) {
  return new Promise((resolve, reject) => {
    const get = url.startsWith('https:') ? httpsGet : httpGet;
    const request = get(url, {agent, timeout: patience}, (response) => {
      if (response.statusCode !== 200) {
        response.resume();
        response.on('error', reject).on('end', () => {
          if (response.statusCode !== 429) return resolve(`expected 200, got ${response.statusCode}`);
          const asked = response.headers['retry-after'];
          reject(new RestAsked(/^\d+$/.test(asked) ? Math.min(Number(asked), longestRest) : usualRest));
        });
        return;
      }
      const hash = createHash('sha256');
      let bytes = 0;
      response.on('data', (chunk) => { hash.update(chunk); bytes += chunk.length; });
      response.on('error', reject);
      response.on('end', () => resolve(
        bytes > size ? `longer than built: ${bytes} bytes, not ${size}`
          : bytes < size ? `shorter than built: ${bytes} bytes, not ${size}`
          : hash.digest('hex') !== digest ? 'another content than built' : null));
    });
    request.on('timeout', () => request.destroy(new Error(`no answer for ${patience / 1000} s`)));
    request.on('error', reject);
  });
}

/// Asks the site at [base] for each of [files], [atOnce] at a time; answers the faults as
/// "path: what is wrong", in the order of the list. When the site asks for a rest, nothing is asked until it is over.
async function faultsIn(files, base, atOnce) {
  const Agent = base.startsWith('https:') ? HttpsAgent : HttpAgent;
  const agent = new Agent({keepAlive: true, maxSockets: atOnce});
  const faults = [];
  let next = 0, restUntil = 0;
  const askRested = async (file) => {
    for (let rests = 0; rests <= mostRests; rests++) {
      while (restUntil > Date.now()) await sleep(restUntil - Date.now());
      try {
        return await faultOf(base + addressOf(file.path), file, agent);
      } catch (error) {
        if (!(error instanceof RestAsked)) throw error;
        // Those who asked at the same time are all refused: the first one says it.
        if (restUntil <= Date.now()) console.log(`${error.message}, after ${next} of ${files.length} files`);
        restUntil = Math.max(restUntil, Date.now() + error.seconds * 1000);
      }
    }
    return `still refused as one request too many after ${mostRests} rests`;
  };
  const worker = async () => {
    while (next < files.length) {
      const at = next++;
      const ask = () => askRested(files[at]);
      // A server may close a waiting connection in the moment it is used again: that is no fault of the file.
      const fault = await ask().catch(ask).catch((error) => `no whole answer: ${error.message}`);
      if (fault) faults[at] = `${files[at].path}: ${fault}`;
    }
  };
  await Promise.all(Array.from({length: Math.min(atOnce, files.length)}, worker));
  agent.destroy();
  return faults.filter(Boolean);
}

/// Whether the text [note] of BUILD.txt names the text [list] of [count] files.
const names = (note, list, count) =>
  note.split(/\r?\n/).includes(`files: ${count} sha256:${createHash('sha256').update(list).digest('hex')}`);

/// Checks the site and says on the console what came of it; answers whether it is whole.
async function check({base, list, note, atOnce}) {
  const text = readFileSync(list, 'utf8');
  const files = listed(text);
  const ofThisBuild = !note || names(readFileSync(note, 'utf8'), text, files.length);
  if (!ofThisBuild) console.error('FILES.txt is not the list BUILD.txt names');
  const faults = await faultsIn(files, base, atOnce);
  for (const fault of faults) console.error(fault);
  if (faults.length) console.error(`${faults.length} of ${files.length} files are not served as they were built`);
  else console.log(`${files.length} files are served as they were built`);
  return ofThisBuild && !faults.length;
}

try {
  if (!await check(settings(process.argv.slice(2)))) process.exitCode = 1;
} catch (error) {
  console.error(error.message);
  process.exitCode = error instanceof UsageError ? 2 : 1;
}
