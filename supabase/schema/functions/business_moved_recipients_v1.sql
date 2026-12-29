-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_recipients_v1(p_departure uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_departures;
begin
  update public.business_departures set told_at = now()
   where id = p_departure and told_at is null and released_at is not null and ended_at is null
  returning * into v;
  if v.id is null then return null; end if;
  return jsonb_build_object('workspace_id', v.business_id, 'members', coalesce(
    (select jsonb_agg(m.id order by m.id) from public.members m
      where m.workspace_id = v.business_id and m.user_id is not null and m.status <> 'exited'), '[]'::jsonb));
end
$function$
