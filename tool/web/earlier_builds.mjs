// SPDX-License-Identifier: AGPL-3.0-or-later
// Keeps the last published builds beside the new one, so that a tab that is
// open while a version is published still finds the parts of its own build.
// builds.json at the root of the site lists what lies in b/: the commit, the
// run that built it, the time it was published and its first-load bytes.
//
//   earlier_builds.mjs plan    prints "<commit> <run>" for each artifact to fetch
//   earlier_builds.mjs publish copies them into the site, writes builds.json
//                              and prints what it did, as Markdown
//
// Both take --build <commit> --keep <number> --live <the builds.json of the
// live site> --status <the answer's HTTP status>; publish also takes
// --dir <site> --run <id> --trace <first-load trace> --earlier <the fetched
// artifacts, a folder for each commit>.
//
// No answer of the live site stops a publication: the new build then goes out
// alone. The list comes from outside, so an entry counts only when every
// value in it is what it has to be. The run is in the list so that exactly
// the published artifact is fetched: another run may use the same name.
import {cp, readFile, stat, writeFile} from 'node:fs/promises';
import {join} from 'node:path';
import {buildFolder, commitPattern, option} from './build_layout.mjs';

/// The entry of the list in [value], with its known fields only, or null
/// when one of them is not what it has to be.
function entryOf(value) {
  const {commit, run, time, first_load_bytes: bytes} = value ?? {};
  const good = typeof commit === 'string' && commitPattern.test(commit) &&
    Number.isSafeInteger(run) && run > 0 && Number.isSafeInteger(bytes) && bytes >= 0 &&
    typeof time === 'string' && /^\d{4}-\d\d-\d\dT[\d:.]+Z$/.test(time) && !Number.isNaN(Date.parse(time));
  return good ? {commit, run, time, first_load_bytes: bytes} : null;
}

/// What the live site says: its good entries, how many were not, and the
/// sentence for the summary when there is no list to go by.
async function readLive(file, status) {
  const none = (note) => ({builds: [], bad: 0, note});
  if (status === '404') return none('The live site has no list of builds yet: this is the first publication with one.');
  if (status !== '200') return none('The live site did not answer with its list of builds: the new build is published alone.');
  let list;
  try {
    list = JSON.parse(await readFile(file, 'utf8'))?.builds;
  } catch {
    list = null;
  }
  if (!Array.isArray(list)) return none('The list of builds on the live site could not be read: the new build is published alone.');
  const builds = list.map(entryOf).filter(Boolean);
  return {builds, bad: list.length - builds.length, note: null};
}

/// The [keep] newest of [builds] besides [commit], each commit once.
function wanted(builds, commit, keep) {
  const newest = [...builds].sort((a, b) => Date.parse(b.time) - Date.parse(a.time));
  const seen = new Set([commit]);
  return newest.filter((b) => !seen.has(b.commit) && seen.add(b.commit)).slice(0, keep);
}

/// Copies the folder of [build] from the fetched artifacts in [earlier] into
/// the site [dir]; false when its artifact is not there or holds no such folder.
async function take(build, earlier, dir) {
  const folder = buildFolder(build.commit);
  const from = join(earlier, build.commit, folder);
  if (!await stat(join(from, 'main.dart.js')).then((s) => s.isFile(), () => false)) return false;
  await cp(from, join(dir, folder), {recursive: true});
  return true;
}

/// More bytes than this on top of the build before, and the run warns.
const growthLimit = 100000;

/// What the first load of [bytes] is beside that of the build [before], if
/// there is one: the sentence for the summary, and the warning when it grew
/// by more than the limit.
function growthOf(bytes, before) {
  const words = (number) => number.toLocaleString('en-US');
  if (!before) return {sentence: `First load: ${words(bytes)} bytes.`, warning: null};
  const more = bytes - before.first_load_bytes;
  const difference = more === 0 ? 'as much as' : `${words(Math.abs(more))} ${more > 0 ? 'more' : 'less'} than`;
  return {
    sentence: `First load: ${words(bytes)} bytes, ${difference} the build before it.`,
    warning: more > growthLimit
      ? `::warning title=First load::The first load grew from ${words(before.first_load_bytes)} to ${words(bytes)} bytes.`
      : null,
  };
}

/// One line of the summary for a build in the list.
const line = (build, what) => `| \`${build.commit.slice(0, 10)}\` | ${build.time} | ${build.first_load_bytes} | ${what} |`;

/// Puts the [earlier] builds of the list beside the new one and writes the
/// new list; returns the summary. A warning goes to stderr: the runner reads
/// it there, and the summary, which is made of stdout, does not hold it.
async function publish(live, builds, {dir, commit, run, trace, earlier}) {
  const {first_frame_bytes: bytes} = JSON.parse(await readFile(trace, 'utf8'));
  const added = entryOf({commit, run: Number(run), time: new Date().toISOString(), first_load_bytes: bytes});
  if (!added) throw new Error(`the new build has no commit, run or first-load bytes: '${commit}', '${run}', '${bytes}'`);
  const growth = growthOf(bytes, wanted(live.builds, commit, 1)[0]);
  if (growth.warning) console.error(growth.warning);
  const list = [added];
  const lines = [line(added, 'new')];
  for (const build of builds) {
    const taken = await take(build, earlier, dir);
    if (taken) list.push(build);
    lines.push(line(build, taken ? 'kept' : 'skipped: its artifact is gone'));
  }
  await writeFile(join(dir, 'builds.json'), JSON.stringify({builds: list}, null, 2) + '\n');
  return [
    '### Builds side by side', '',
    ...(live.note ? [live.note, ''] : []),
    ...(live.bad ? [`${live.bad} entries of the live list could not be read and were left out.`, ''] : []),
    growth.sentence, '',
    '| Build | Published | First load, bytes | |', '| --- | --- | ---: | --- |', ...lines,
  ].join('\n');
}

const [command, ...args] = process.argv.slice(2);
try {
  const commit = option(args, '--build', '');
  buildFolder(commit); // refuses a name that is not a whole commit
  const keep = Number(option(args, '--keep', '2'));
  if (!Number.isInteger(keep) || keep < 0) throw new Error('--keep is a number of builds, 0 or more');
  const live = await readLive(option(args, '--live', ''), option(args, '--status', ''));
  const builds = wanted(live.builds, commit, keep);
  if (command === 'plan') {
    for (const build of builds) console.log(`${build.commit} ${build.run}`);
  } else if (command === 'publish') {
    const value = (name) => option(args, name, '');
    console.log(await publish(live, builds, {
      dir: value('--dir'), commit, run: value('--run'), trace: value('--trace'), earlier: value('--earlier'),
    }));
  } else {
    throw new Error(`say plan or publish, not '${command ?? ''}'`);
  }
} catch (error) {
  console.error(`earlier builds: ${error.message}`);
  process.exitCode = 1;
}
