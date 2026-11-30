-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_body_workspaces(p_body text)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m text[];
  v_kind text;
  v_id uuid;
  v_ws uuid;
  v_out uuid[] := '{}';
begin
  if p_body is null then return v_out; end if;
  for m in
    select regexp_matches(p_body,
      '\[(res|space|ref):(?:([a-z]+):)?([0-9a-fA-F-]{36})\|', 'g')
  loop
    v_kind := case m[1] when 'res' then 'res' else m[2] end;
    begin
      v_id := m[3]::uuid;
    exception when others then
      continue;
    end;
    v_ws := public.message_ref_workspace(v_kind, v_id);
    if v_ws is not null and not (v_ws = any(v_out)) then
      v_out := v_out || v_ws;
    end if;
  end loop;
  return v_out;
end;
$function$
