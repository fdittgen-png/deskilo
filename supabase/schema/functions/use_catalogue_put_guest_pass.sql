-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_guest_pass(g guest_passes)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = g.workspace_id;
  perform public.use_catalogue_put_holding(g.workspace_id, g.member_id,
    (select p.id from public.session_entitlement_products p
      where p.workspace_id = g.workspace_id and p.legacy ->> 'table' = 'guest_pass_offers' and p.legacy ->> 'id' = g.offer_id::text),
    jsonb_build_object('table', 'guest_passes', 'id', g.id::text), 0,
    (g.starts_at at time zone v_tz)::date, ((g.ends_at - interval '1 microsecond') at time zone v_tz)::date);
end
$function$
