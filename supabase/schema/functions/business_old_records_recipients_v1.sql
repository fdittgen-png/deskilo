-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_recipients_v1(p_departure uuid, p_about text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_business uuid;
begin
  update public.business_old_records r set told_at = case when p_about = 'question' then now() else r.told_at end,
         told_goes_at = case when p_about = 'goes' then now() else r.told_goes_at end
   where r.departure_id = p_departure and r.began_at is null
     and case p_about when 'question' then r.told_at is null when 'goes' then r.told_goes_at is null and r.agreed_at is not null else false end;
  if not found then return null; end if;
  select d.business_id into v_business from public.business_departures d where d.id = p_departure;
  return jsonb_build_object('workspace_id', v_business, 'members', coalesce((select jsonb_agg(m.id order by m.id) from public.members m
    where m.workspace_id = v_business and m.user_id is not null and m.status <> 'exited'), '[]'::jsonb));
end
$function$
