-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_my_session_holdings(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not public.feature_effective(c.workspace_id, 'sessionPasses')
              then public.mcp_outcome('denied', null, 'not_exposed') else
         public.mcp_outcome('completed', jsonb_build_object('items', coalesce((
    select jsonb_agg(h order by h->>'valid_from' desc, h->>'holding_id')
      from (select jsonb_build_object('holding_id', e.id, 'kind', e.product ->> 'kind', 'product', e.product ->> 'name',
                     'sessions_left', e.sessions_left, 'valid_from', e.valid_from, 'valid_until', e.valid_until,
                     'state', e.state) as h
              from public.session_entitlements e
             where e.workspace_id = c.workspace_id and e.member_id = c.member_id and e.unit = 'session'
            union all
            select jsonb_build_object('holding_id', u.id, 'kind', 'subscription', 'product', u.product ->> 'name',
                     'sessions_left', null, 'valid_from', u.start_date, 'valid_until', u.end_date, 'state', u.state)
              from public.session_subscriptions u
             where u.workspace_id = c.workspace_id and u.member_id = c.member_id) q), '[]'::jsonb))) end
$function$
