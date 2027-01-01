#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""publish_wiki.py: copies the pages of docs/wiki to the published wiki, and never replaces what somebody wrote there.

Why (1 Jan 2027): the pages were copied by hand after a merge, and six of them stood behind master for one to three weeks.

  python3 scripts/publish_wiki.py --check               are the pages fit to be copied? Reads docs/wiki only
  python3 scripts/publish_wiki.py WIKI                  copies into WIKI, a clone of the wiki, commits and pushes
  python3 scripts/publish_wiki.py WIKI --dry-run        says what it would copy and changes nothing
  python3 scripts/publish_wiki.py WIKI --overwrite      replaces a page written by hand too; its text stays in the wiki's history

Copied: every page except the user and setup guides, which live on the guide site, and the images these pages show.
A page (or an image) on the wiki is replaced only when its content is one that docs/wiki has held at some time. Any other
content was written on the wiki itself: it stays, the run names it, copies the rest and ends red. Then take the text over
into docs/wiki, or run again with --overwrite. What exists only on the wiki is never deleted, only named.
Needs the whole history of docs/wiki; the contents of old files are not needed (fetch with --filter=blob:none).
Exit: 0 copied or nothing to copy, 1 a page is not fit or was written by hand, 2 wrong use or a shortened history.
"""
import hashlib, os, re, subprocess, sys

SOURCE = 'docs/wiki'
# The guides: published as the guide site and in the app's help, never as wiki pages (.claude/commands/doc-wiki.md).
GUIDES = {'User-Guide', 'Guide-utilisateur', 'Benutzerhandbuch', 'Guia-de-usuario', 'Guida-utente', 'Setup-Guide',
          'Guide-de-demarrage', 'Einrichtungsanleitung', 'Guia-de-puesta-en-marcha', 'Guida-di-avvio'}
SIDEBAR = '_Sidebar.md'


def git(folder, *args):
    run = subprocess.run(['git', '-C', folder, *args], capture_output=True, text=True)
    if run.returncode: sys.exit(f'publish_wiki: git {args[0]} failed in {folder}: {run.stderr.strip()}')
    return run.stdout


def read(path):
    with open(path, 'rb') as f: return f.read()


def blob(data):
    """The name git gives this content."""
    return hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()


def pages():
    """The pages that are copied, as file names."""
    return sorted(f for f in os.listdir(SOURCE) if f.endswith('.md') and f[:-3] not in GUIDES)


def prose(page):
    """The text of a page without its code blocks: a link in an example is no link."""
    return re.sub(r'^ *```.*?^ *```', '', read(f'{SOURCE}/{page}').decode(), flags=re.S | re.M)


def links(page):
    """Where the page links to inside the wiki, without the part after #."""
    text = prose(page)
    found = re.findall(r'\]\(([^)\s]+)', text) + re.findall(r'href="([^"]+)"', text)
    return {u.split('#')[0] for u in found if not re.match(r'[a-z]+:|#|images/', u)} - {''}


def images(page):
    return set(re.findall(r'images/[^"\'()\s,]+\.(?:jpg|png|svg|gif)', prose(page)))


def unfit():
    """What would be broken on the wiki, one line each."""
    here, out = pages(), []
    for page in here:
        for target in sorted(links(page)):
            if target in GUIDES: out.append(f'{page} links the guide {target}: link its page on the guide site')
            elif target + '.md' not in here: out.append(f'{page} links {target}, which is no page')
        out += [f'{page} shows {i}, which is not in {SOURCE}/images' for i in sorted(images(page)) if not os.path.exists(f'{SOURCE}/{i}')]
    listed = links(SIDEBAR) if SIDEBAR in here else set()
    out += [f'{page} is not listed in {SIDEBAR}' for page in here if page != SIDEBAR and page[:-3] not in listed]
    return out


def held(path):
    """Every content docs/wiki has held under this name."""
    log = git('.', 'log', '--full-history', '-m', '--raw', '--no-abbrev', '--no-renames', '--format=', '--', f'{SOURCE}/{path}')
    return {line.split()[3] for line in log.splitlines() if line.startswith(':')}


def published(wiki):
    """What the wiki holds: {file: content name}."""
    return {line.split('\t')[1]: line.split()[2] for line in git(wiki, 'ls-tree', '-r', '-z', 'HEAD').split('\0') if line}


def say(text):
    print(text)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as f: f.write(text + '\n')


def main(args):
    flags, names = {a for a in args if a.startswith('--')}, [a for a in args if not a.startswith('--')]
    check = '--check' in flags
    if flags - {'--check', '--dry-run', '--overwrite'} or len(names) != (0 if check else 1) or not os.path.isdir(SOURCE):
        print(__doc__, file=sys.stderr); return 2
    bad = unfit()
    for line in bad: say(f'- {line}')
    if bad: say(f'{len(bad)} thing(s) to repair in {SOURCE}; nothing was copied.'); return 1
    if check: say(f'{len(pages())} pages are fit to be copied.'); return 0
    if git('.', 'rev-parse', '--is-shallow-repository').strip() == 'true':
        print('publish_wiki: the history is cut off, so a page written by hand cannot be told from an old one: git fetch --unshallow', file=sys.stderr)
        return 2

    wiki, there = names[0], published(names[0])
    copy, by_hand = [], []
    for f in pages() + sorted(set().union(*map(images, pages()))):
        data = read(f'{SOURCE}/{f}')
        if there.get(f) == blob(data): continue
        if f in there and there[f] not in held(f):
            by_hand.append(f)
            if '--overwrite' not in flags: continue
        copy.append((f, data))
    only_there = sorted(f for f in there if f.endswith('.md') and not os.path.exists(f'{SOURCE}/{f}'))

    head = git('.', 'rev-parse', '--short=9', 'HEAD').strip()
    say(f'The wiki equals {SOURCE} at {head}.' if not copy and not by_hand else f'From {SOURCE} at {head}:')
    for f, _ in copy: say(f'- {f}: {"new" if f not in there else "replaced, though written by hand" if f in by_hand else "brought up to date"}')
    if only_there: say(f'Only on the wiki, left as they are: {", ".join(only_there)}.')
    if copy and '--dry-run' not in flags:
        for f, data in copy:
            os.makedirs(os.path.dirname(f'{wiki}/{f}') or '.', exist_ok=True)
            with open(f'{wiki}/{f}', 'wb') as out: out.write(data)
        git(wiki, 'add', '--', *(f for f, _ in copy))
        git(wiki, 'commit', '-q', '-m', f'{SOURCE} at {head}', '-m', '\n'.join(f for f, _ in copy))
        git(wiki, 'push', '-q', 'origin', 'HEAD')
    if by_hand and '--overwrite' not in flags:
        say(f'Written on the wiki itself, so left as they are: {", ".join(by_hand)}. Take the text over into {SOURCE}, '
            'or run again and choose to overwrite; the old text stays in the history of the wiki.')
        return 1
    return 0


if __name__ == '__main__': sys.exit(main(sys.argv[1:]))
