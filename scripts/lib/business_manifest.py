# SPDX-License-Identifier: AGPL-3.0-or-later
"""Whether a manifest is one that scripts/business_move.py out writes: each part is there, of its kind and in the one form out gives it.
Nothing of it is used before this has said yes."""
import re
import time
import uuid

from lib.business_files import good_path

SUM = re.compile(r'[0-9a-f]{64}')
PRINT = re.compile(r'[0-9a-f]{32}')
NAME = re.compile(r'[a-z_][a-z0-9_-]*')
MOMENT = re.compile(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ')
PARTS = {'format', 'made_at', 'server', 'schema', 'fingerprint', 'columns', 'businesses', 'owner', 'answers', 'sequences', 'files_not_here',
         'left_behind', 'connections', 'tables', 'at_rest', 'written_at_rest', 'files', 'buckets', 'files_listed_at', 'move', 'figures'}


def number(value):
    """Whether [value] is a count."""
    return type(value) is int and 0 <= value < 2 ** 63


def text(value, form):
    """Whether [value] is a text of this [form] from its first to its last character."""
    return type(value) is str and form.fullmatch(value) is not None


def an_id(value):
    """Whether [value] is an id, written the way the database writes it."""
    try:
        return type(value) is str and str(uuid.UUID(value)) == value
    except ValueError:
        return False


def moment(value):
    """Whether [value] is a moment that exists."""
    if not text(value, MOMENT):
        return False
    try:
        return bool(time.strptime(value, '%Y-%m-%dT%H:%M:%SZ'))
    except ValueError:
        return False


def each(value, key, content):
    """Whether [value] is an object whose every name is a [key] and whose every entry is a [content]."""
    return type(value) is dict and all(key(k) and content(v) for k, v in value.items())


def many(value, content):
    """Whether [value] is a list whose every entry is a [content]."""
    return type(value) is list and all(map(content, value))


def figures(value):
    """Whether [value] holds the figures of the sheet for the owner (business_move_sheet.py). Of which businesses is compared with the rows."""
    name, words = lambda v: text(v, NAME), lambda v: type(v) is str and v.isprintable()
    currency = lambda v: text(v, re.compile('[A-Z]{3}'))
    amounts = lambda v: each(v, currency, lambda n: type(n) is int and abs(n) < 2 ** 63)
    one = lambda f: (type(f) is dict and set(f) == {'name', 'language', 'environment', 'counts', 'uncosted', 'money', 'digits', 'numbers'}
                     and words(f['name']) and words(f['language']) and words(f['environment']) and each(f['counts'], name, number)
                     and number(f['uncosted']) and type(f['money']) is dict and set(f['money']) == {'books', 'stock', 'open', 'refund'}
                     and all(map(amounts, f['money'].values())) and each(f['digits'], currency, lambda n: number(n) and n < 10)
                     and each(f['numbers'], name, words))
    return type(value) is dict and set(value) == {'at', 'rooms'} and moment(value['at']) and each(value['rooms'], an_id, one)


def whole(m):
    """Whether [m] is a manifest in every part. Sums and names are compared with the files and the server afterwards."""
    name, words = lambda v: text(v, NAME), lambda v: type(v) is str and v.isprintable()
    column = lambda c: type(c) is list and len(c) == 3 and words(c[0]) and type(c[1]) is bool and type(c[2]) is bool
    table = lambda t: (type(t) is dict and set(t) == {'rows', 'columns', 'types', 'sha256'} and number(t['rows']) and many(t['columns'], name)
                       and many(t['types'], words) and text(t['sha256'], SUM))
    rest = lambda r: (type(r) is dict and set(r) == {'business', 'since', 'reason', 'rights_used'} and r['business'] in m['businesses']
                      and words(r['since']) and r['reason'] in ('moving_away', 'moved_away', 'arrived', 'other') and number(r['rights_used']))
    file = lambda f: (type(f) is dict and set(f) == {'bucket', 'path', 'size', 'type', 'sha256'} and type(f['bucket']) is str
                      and good_path(f['bucket'], f['path'], m['businesses']) and number(f['size']) and words(f['type']) and text(f['sha256'], SUM))
    bucket = lambda b: type(b) is list and len(b) == 2 and (b[0] is None or number(b[0])) and many(b[1], words)
    # The place a last copy was made for. people: the SHA-256 of each member's code; a copy without them brings none.
    move = lambda v: v is None or (type(v) is dict and set(v) == {'business', 'place', 'server', 'release', 'people'}
                                   and v['business'] in m['businesses'] and an_id(v['place'])
                                   and an_id(v['server']) and text(v['release'], SUM) and each(v['people'], an_id, lambda p: text(p, SUM)))
    # What the business was connected to there: a kind, the name of a provider or a program, and how many.
    connection = lambda c: (type(c) is dict and set(c) == {'kind', 'name', 'count'} and text(c['kind'], NAME) and words(c['name']) and number(c['count']))
    said = m.get('answers')
    return (
        set(m) == PARTS and move(m['move']) and moment(m['made_at']) and an_id(m['server']) and number(m['schema']) and text(m['fingerprint'], SUM)
        and many(m['businesses'], an_id) and 1 <= len(set(m['businesses'])) == len(m['businesses']) <= 2
        and (m['owner'] is None or an_id(m['owner']))
        and all(each(m[part], name, number) for part in ('sequences', 'files_not_here', 'left_behind'))
        and many(m['connections'], connection)
        and each(m['columns'], name, lambda t: each(t, name, column)) and each(m['tables'], name, table)
        and many(m['at_rest'], rest) and many(m['written_at_rest'], name)
        and (m['files'] is None or many(m['files'], file) and len({(f['bucket'], f['path']) for f in m['files']}) == len(m['files']))
        and each(m['buckets'], name, bucket) and (m['files_listed_at'] is None or moment(m['files_listed_at']))
        and figures(m['figures']) and type(said) is dict and set(said) == {'signatures', 'books', 'computed'}
        and each(said['signatures'], an_id, lambda v: v in ('verified', 'altered', 'unverifiable')) and many(said['books'], lambda v: text(v, PRINT))
        and each(said['computed'], lambda k: type(k) is str and all(map(name, k.split('.'))), lambda v: text(v, PRINT)))
