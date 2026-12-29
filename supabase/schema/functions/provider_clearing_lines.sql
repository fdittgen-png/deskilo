-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_clearing_lines(p_issuer_site_id uuid, p_day date, p_paid bigint, p_split jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_rest bigint := p_paid;
  v_clearing jsonb := '[]'::jsonb;
begin
  if p_paid > 0 then
    for e in select * from jsonb_array_elements(coalesce(p_split, '[]'::jsonb)) loop
      v_clearing := v_clearing || public.posting_line(p_issuer_site_id, coalesce(e ->> 'role', 'clearing'), e ->> 'provider', p_day,
                                                      (e ->> 'cents')::bigint, true);
      v_rest := v_rest - (e ->> 'cents')::bigint;
    end loop;
  end if;
  return public.posting_line(p_issuer_site_id, 'bank', null, p_day, v_rest, true) || v_clearing;
end;
$function$
