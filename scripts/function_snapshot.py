#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# #4397 (part 2) -- the readable body of every public function, one file per function name: supabase/schema/functions/<name>.sql
# holds pg_get_functiondef of each of its overloads, in the order of their identity arguments, exactly the text whose digest
# assets/instance/contract.txt carries. A patch by anchor then shows as a diff of real text.
#
#   python3 scripts/function_snapshot.py sql [--only name,name]     the query; run it where the migrations are applied
#   python3 scripts/function_snapshot.py write <result.json> <dir> [--partial]
#                                                                  write the files from the query's JSON answer; without
#                                                                  --partial, a file whose function is gone is removed
#
# The database job (scripts/contract_check.sh) runs the query on the replay, writes report/functions/ and fails when the committed
# supabase/schema/functions/ differs. A lane predicts the files of the functions its migration changes on dev, in the same
# rolled-back step as tool/contract_predict.dart: `sql --only <names>` after the migration, then `write ... --partial`.
import json
import os
import re
import sys

_NAME = re.compile(r'^[a-z_][a-z0-9_]*$')
# every file carries the licence (test/lint/spdx_headers_test) and says where it comes from; the job and a lane write the
# same header, so the comparison stays byte for byte
HEADER = ('-- SPDX-License-Identifier: AGPL-3.0-or-later\n'
          '-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).\n')


def query(only=None):
    where = ''
    if only:
        names = [n for n in only if _NAME.match(n)]
        if len(names) != len(only):
            raise SystemExit('function_snapshot: a name is not a plain identifier')
        where = " and p.proname in (" + ', '.join(f"'{n}'" for n in names) + ")"
    return (
        "select coalesce(json_object_agg(s.proname, s.defs order by s.proname), '{}'::json) from ("
        " select p.proname, string_agg(pg_get_functiondef(p.oid), E'\\n' order by pg_get_function_identity_arguments(p.oid)) as defs"
        " from pg_proc p join pg_namespace n on n.oid = p.pronamespace"
        " where n.nspname = 'public'" + where +
        " group by p.proname) s"
    )


def write(result_path, out_dir, partial):
    with open(result_path, encoding='utf-8') as f:
        raw = f.read().strip()
    bodies = json.loads(raw) if raw else {}
    if not isinstance(bodies, dict):
        raise SystemExit('function_snapshot: the answer is not a JSON object of name -> definitions')
    os.makedirs(out_dir, exist_ok=True)
    for name, text in bodies.items():
        if not _NAME.match(name):
            raise SystemExit(f'function_snapshot: {name!r} is not a plain identifier')
        with open(os.path.join(out_dir, name + '.sql'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(HEADER + text.rstrip('\n') + '\n')
    if not partial:
        for file in os.listdir(out_dir):
            if file.endswith('.sql') and file[:-4] not in bodies:
                os.remove(os.path.join(out_dir, file))
    return len(bodies)


def main(argv):
    if len(argv) >= 1 and argv[0] == 'sql':
        only = None
        if len(argv) == 3 and argv[1] == '--only':
            only = [n for n in argv[2].split(',') if n]
        print(query(only))
        return 0
    if len(argv) >= 3 and argv[0] == 'write':
        n = write(argv[1], argv[2], partial='--partial' in argv[3:])
        print(f'function_snapshot: {n} functions written to {argv[2]}')
        return 0
    print(__doc__ or 'usage: function_snapshot.py sql [--only names] | write <result.json> <dir> [--partial]', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
