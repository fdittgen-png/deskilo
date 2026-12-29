-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.businesses_at_rest;
begin
  if not coalesce(public.is_member_of(p_workspace_id), false) then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  return jsonb_build_object('at_rest', v.workspace_id is not null, 'since', v.rested_at, 'reason', v.reason);
end
$function$
