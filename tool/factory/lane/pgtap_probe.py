#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Turn a pgTAP test file into one rolled-back probe (a DO block) for execute_sql.

Splits the file into statements (respecting dollar quotes, quotes and -- comments), drops the
file's own begin/rollback/finish, and runs each statement in its own subtransaction, collecting
`not ok` lines. The block ends with an exception carrying the result, so nothing persists.
Usage: pgtap_probe.py <file.sql> [<extra statement to run first> ...] > probe.sql
"""
import re
import sys


def statements(text):
    out, buf, i, n = [], [], 0, len(text)
    tag = None
    in_quote = False
    while i < n:
        c = text[i]
        if tag:
            if text.startswith(tag, i):
                buf.append(tag)
                i += len(tag)
                tag = None
                continue
            buf.append(c)
            i += 1
            continue
        if in_quote:
            buf.append(c)
            if c == "'":
                if i + 1 < n and text[i + 1] == "'":
                    buf.append("'")
                    i += 2
                    continue
                in_quote = False
            i += 1
            continue
        if text.startswith('--', i):
            j = text.find('\n', i)
            i = n if j < 0 else j + 1
            continue
        m = re.match(r'\$[A-Za-z0-9_]*\$', text[i:])
        if m:
            tag = m.group(0)
            buf.append(tag)
            i += len(tag)
            continue
        if c == "'":
            in_quote = True
            buf.append(c)
            i += 1
            continue
        if c == ';':
            s = ''.join(buf).strip()
            if s:
                out.append(s)
            buf = []
            i += 1
            continue
        buf.append(c)
        i += 1
    s = ''.join(buf).strip()
    if s:
        out.append(s)
    return out


def main():
    text = open(sys.argv[1], encoding='utf-8').read()
    extra = sys.argv[2:]
    stmts = [s for s in statements(text)
             if not re.fullmatch(r'(begin|rollback|commit)', s, re.I)
             and not re.match(r'select \* from finish\(\)', s, re.I)]
    stmts = extra + stmts
    tag = '$x$'
    assert all(tag not in s for s in stmts), 'probe tag collides'
    arr = ',\n'.join(f'{tag}{s}{tag}' for s in stmts)
    print(f"""do $probe$
declare
  s text;
  v text;
  v_log text := '';
  k int := 0;
begin
  create extension if not exists pgtap with schema extensions;
  perform set_config('search_path', 'public, extensions', true);
  foreach s in array array[
{arr}
  ] loop
    k := k + 1;
    begin
      if s ~* '^\\s*select' then
        for v in execute s loop
          if v like 'not ok%' then v_log := v_log || ' | #' || k || ' ' || v; end if;
        end loop;
      else
        execute s;
      end if;
    exception when others then
      v_log := v_log || ' | #' || k || ' ERROR ' || sqlerrm;
    end;
  end loop;
  raise exception 'PROBE failed=% log=%', num_failed(), v_log;
end
$probe$;""")


main()
