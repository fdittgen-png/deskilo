# SPDX-License-Identifier: AGPL-3.0-or-later
import re,sys
src=open(sys.argv[1]).read()
stmts=[];cur='';tag=None
for line in src.splitlines(keepends=True):
    s=line.strip()
    if tag is None and (s.startswith('--') or not s) and not cur.strip():
        continue
    cur+=line
    for m in re.finditer(r'\$[a-z_]*\$',line):
        t=m.group(0)
        if tag is None: tag=t
        elif t==tag: tag=None
    if tag is None and s.endswith(';'):
        st=cur.strip().rstrip(';').strip()
        if st.lower() not in ('begin','rollback') and st: stmts.append(st)
        cur=''
assert '$x$' not in src
arr=',\n'.join('$x$'+st+'$x$' for st in stmts)
print(f"""do $probe$
declare s text; v text; v_log text := ''; n int := 0;
begin
  create extension if not exists pgtap with schema extensions;
  foreach s in array array[{arr}] loop
    n := n + 1;
    begin
      if s ~* '^\\s*select' then execute s into v; if v like 'not ok%' then v_log := v_log || ' | ' || v; end if;
      else execute s; end if;
    exception when others then v_log := v_log || ' | STMT ' || n || ' ERR ' || sqlerrm;
    end;
  end loop;
  raise exception 'PROBE stmts=% failed=% log=%', n, num_failed(), v_log;
end $probe$;""")
