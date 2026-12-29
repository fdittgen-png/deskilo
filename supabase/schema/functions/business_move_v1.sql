-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v public.business_departures;
begin
  select * into v from public.business_departures d
   where d.business_id = v_main and d.ended_at is null;
  if v.id is null then return '{"agreed": false}'; end if;
  return jsonb_build_object('agreed', true, 'agreed_at', v.agreed_at, 'name', v.to_label, 'address', v.to_address, 'country', v.to_country,
                            'released_at', v.released_at, 'release', case when v.released_at is not null then v.release end);
end
$function$
