-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_connections_here(p_rooms uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid := public.business_rest_main_room(p_rooms);
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('kind', f.kind, 'name', f.name, 'count', f.n) order by k.place, f.name), '[]')
      from (select 'payments' as kind, c.provider as name, count(*) as n from public.payment_credentials c where c.workspace_id = v group by c.provider
            union all
            select 'einvoices', '', count(*) from public.einvoice_credentials c where c.workspace_id = v
            union all
            select 'tse', '', count(*) from public.counter_tse_connections c where c.workspace_id = v
            union all
            select 'terminals', '', count(*) from public.till_terminals t where t.workspace_id = v and t.status = 'paired'
            union all
            select 'boards', '', count(*) from public.kiosk_devices d where d.workspace_id = v and d.revoked_at is null
            union all
            select 'badges', '', count(*) from public.member_badges b where b.workspace_id = v and b.kind is distinct from 'qr' and b.revoked_at is null
            union all
            select 'public_page', '', count(*) from public.public_workspace_cards c where c.workspace_id = v
            union all
            select 'accounting', a.target_id, count(*) from public.accounting_connections a
             where a.workspace_id = v and a.status = 'connected' group by a.target_id
            union all
            select 'assistants', '', count(*) from public.mcp_connection_scopes s where s.workspace_id = v and s.revoked_at is null
            union all
            select 'calendars', '', count(*) from public.me_calendar_feeds f
             where exists (select 1 from public.members m where m.workspace_id = v and m.user_id = f.user_id and m.status <> 'exited')
            union all
            select 'partners', '', count(*) from public.remote_business_links l
             where l.workspace_id = v and l.state in ('active', 'paused_us', 'paused_them') and (l.out_secret_id is not null or public.business_moved_away(v))
            union all
            select 'invitations', '', (select count(*) from public.invitations i where i.workspace_id = v and i.redeemed_at is null and i.expires_at > now())
                                    + (select count(*) from public.billing_access_grants g where g.workspace_id = v and g.revoked_at is null)) f
      join public.business_connection_kinds() k on k.kind = f.kind
     where f.n > 0);
end
$function$
