-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tender_key(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_key text;
begin
  for v_try in 1 .. 20 loop
    v_bytes := extensions.gen_random_bytes(6);
    v_key := '';
    for i in 0 .. 5 loop
      v_key := v_key || substr(v_alphabet, 1 + get_byte(v_bytes, i) % length(v_alphabet), 1);
    end loop;
    if not exists (select 1 from public.counter_tenders t
                    where t.workspace_id = p_workspace_id and t.kind = 'card' and t.provider_key = v_key) then
      return v_key;
    end if;
  end loop;
  raise exception 'no free card reference was found' using errcode = 'DKL11', detail = 'reference_exhausted';
end
$function$
