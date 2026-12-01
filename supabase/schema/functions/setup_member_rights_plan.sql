-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_member_rights_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_changes jsonb;
begin
  if coalesce(p_args->>'preset', '') <> 'members_can_book' then
    raise exception 'preset is members_can_book' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('field', e.perm, 'from', false, 'to', true) order by e.ord), '[]'::jsonb)
    into v_changes
    from unnest(array['makeReservations', 'viewCalendar', 'useMessages', 'viewMyMoney']) with ordinality e(perm, ord)
   where not public.role_holds(p_workspace_id, 'member', e.perm);
  if v_changes = '[]'::jsonb then
    raise exception 'the members role already holds these permissions' using errcode = '22023';
  end if;
  return jsonb_build_object('changes', v_changes, 'revision', md5(v_changes::text));
end;
$function$
