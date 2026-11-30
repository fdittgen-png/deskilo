-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_mcp_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_ready jsonb;
  v_probe public.mcp_endpoint_probes;
begin
  perform public.instance_operator_require(false);
  v_ready := public.operator_mcp_readiness();
  select * into v_probe from public.mcp_endpoint_probes order by id desc limit 1;
  return jsonb_build_object(
    'installation_id', v_ready->'installation_id',
    'enabled', v_ready->'enabled',
    'epoch', v_ready->'epoch',
    'blockers', v_ready->'blockers',
    'second_factor', coalesce(auth.jwt()->>'aal', 'aal1') = 'aal2',
    'google_session', public.mcp_google_session(),
    'allow_loopback_clients', coalesce((select allow_loopback_clients
                                          from public.mcp_installation_settings), false),
    'endpoint', public.mcp_endpoint_resolved(),
    'endpoint_probe', case when v_probe.id is null then jsonb_build_object('state', 'missing')
      else jsonb_build_object('state', coalesce(v_probe.verdict, 'pending'), 'reason', v_probe.reason,
                              'endpoint_url', v_probe.endpoint_url,
                              'published_resource', v_probe.published_resource,
                              'requested_at', v_probe.requested_at,
                              'fresh', v_probe.requested_at >= now() - make_interval(mins => (public.setting_value(null, 'mcp.probe_freshness_minutes') #>> '{}')::int)) end,
    'operator_grant_available', not exists (
      select 1 from public.database_administrators a
       where a.installation_id = public.installation_id() and a.status = 'active'
         and a.local_user_id is distinct from auth.uid()),
    'administrators', coalesce((
      select jsonb_agg(jsonb_build_object(
               'user_id', a.local_user_id,
               'name', coalesce(nullif(p.display_name, ''), u.email, a.local_user_id::text),
               'can_provision', a.can_provision,
               'me', a.local_user_id = auth.uid())
             order by coalesce(nullif(p.display_name, ''), u.email))
        from public.database_administrators a
        left join public.profiles p on p.id = a.local_user_id
        left join auth.users u on u.id = a.local_user_id
       where a.installation_id = public.installation_id() and a.status = 'active'), '[]'::jsonb),
    'candidates', coalesce((
      select jsonb_agg(jsonb_build_object(
               'user_id', b.local_user_id,
               'name', coalesce(nullif(p.display_name, ''), u.email, b.local_user_id::text),
               'me', b.local_user_id = auth.uid())
             order by coalesce(nullif(p.display_name, ''), u.email))
        from public.identity_bindings b
        left join public.profiles p on p.id = b.local_user_id
        left join auth.users u on u.id = b.local_user_id
       where b.installation_id = public.installation_id() and b.status = 'active'
         and not exists (select 1 from public.database_administrators a
                          where a.installation_id = b.installation_id
                            and a.local_user_id = b.local_user_id and a.status = 'active')), '[]'::jsonb),
    'eligible_users', coalesce((
      select jsonb_agg(jsonb_build_object(
               'user_id', g.local_user_id,
               'name', public.mcp_person_name(g.local_user_id),
               'expires_at', g.expires_at,
               'granted_by', case when x.id is not null then 'operator' else 'admin' end,
               'self_grant', coalesce((x.detail->>'self_grant')::boolean, false),
               'me', g.local_user_id = auth.uid())
             order by g.expires_at, g.local_user_id)
        from public.mcp_eligibility_grants g
        left join lateral (
          select d.id, d.detail from public.database_authority_audit d
           where d.action = 'eligibility_granted_by_operator'
             and d.detail->>'decision_id' = g.decision_id::text
           limit 1) x on true
       where g.installation_id = public.installation_id() and g.status = 'active'
         and g.expires_at > now()), '[]'::jsonb),
    'clients', coalesce((
      select jsonb_agg(jsonb_build_object(
               'client_id', c.id::text,
               'name', coalesce(nullif(c.client_name, ''), c.id::text),
               'registered_at', c.created_at,
               'status', coalesce(m.status, 'waiting'),
               'family', public.mcp_client_family(c.redirect_uris::text),
               'redirect_hosts', (select coalesce(jsonb_agg(distinct public.mcp_redirect_host(btrim(r))), '[]'::jsonb)
                                    from unnest(regexp_split_to_array(coalesce(c.redirect_uris::text, ''), ',')) r
                                   where public.mcp_redirect_host(btrim(r)) is not null))
             order by c.created_at desc)
        from auth.oauth_clients c
        left join public.mcp_clients m on m.client_id = c.id::text
       where c.deleted_at is null), '[]'::jsonb));
end;
$function$
