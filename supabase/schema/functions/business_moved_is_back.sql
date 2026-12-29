-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_is_back(p_rooms uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
   where workspace_id = any (p_rooms) and kind = 'link.moved' and state in ('pending', 'sending');
  perform public.business_outbox_put(l.link_id, case when l.we_paused_at is null then 'link.resumed' else 'link.paused' end)
     from public.remote_business_links l
    where l.workspace_id = any (p_rooms) and l.active_at is not null and l.ended_at is null and l.out_secret_id is not null;
end
$function$
