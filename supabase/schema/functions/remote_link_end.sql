-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_end(p_link_id uuid, p_by_us boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.remote_business_links;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
   where link_id = p_link_id and workspace_id = l.workspace_id and state in ('pending', 'sending')
     and not (p_by_us and kind = 'link.claim' and attempts > 0
              and exists (select 1 from public.remote_business_links k where k.link_id = p_link_id and k.out_secret_id is null));
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where link_id = p_link_id and workspace_id = l.workspace_id and used_at is null and revoked_at is null;
  update public.remote_business_links set ended_at = now(), ended_by_us = p_by_us where link_id = p_link_id returning * into l;
  if p_by_us and (l.out_secret_id is not null
                  or exists (select 1 from public.business_outbox o where o.link_id = p_link_id and o.state in ('pending', 'sending'))) then
    perform public.business_outbox_put(p_link_id, 'link.ended');
  else
    delete from public.remote_link_handshakes where link_id = p_link_id and not inviting;
    update public.remote_business_links set out_secret_id = null where link_id = p_link_id;
  end if;
end;
$function$
