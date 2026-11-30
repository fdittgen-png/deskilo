-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_personal_workspace_refs_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_home text := public.installation_id()::text;
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'home', public.personal_home_descriptor(),
    'billing_sources', coalesce((
      select jsonb_agg(jsonb_build_object(
               'network_id', w.network_id, 'workspace_id', w.id, 'workspace_name', w.name,
               'financial_subject_id', g.financial_subject_id, 'grant_id', g.id,
               'purpose', g.purpose, 'accepted_at', g.accepted_at)
             order by w.name, g.accepted_at, g.id)
        from public.billing_access_grants g
        join public.workspaces w on w.id = g.workspace_id
       where g.principal_user_id = v_me and g.revoked_at is null), '[]'::jsonb),
    'refs', coalesce((
      select jsonb_agg(jsonb_build_object(
               'network_id', x.ref,
               'installation_id', split_part(x.ref, ':', 1),
               'workspace_id', split_part(x.ref, ':', 2),
               'hosted_here', split_part(x.ref, ':', 1) = v_home,
               'label', case when split_part(x.ref, ':', 1) = v_home
                             then (case when m.status is not null or w.visibility_set_at is not null
                                        then w.name end)
                             when f.status is not null and f.status <> 'tombstone'
                                  and exists (select 1 from public.enrolled_installations e
                                               where e.installation_id = f.source_installation_id
                                                 and e.enabled and e.enrolled_at = f.enrolment_epoch)
                             then f.workspace_name end,
               'status', coalesce(m.status, nullif(f.status, 'tombstone')),
               'freshness', case when split_part(x.ref, ':', 1) = v_home then 'local'
                                 when f.status is null then 'unavailable'
                                 when public.membership_fact_in_force(v_me, x.ref, array[f.status])
                                   then 'verified'
                                 else 'stale' end,
               'is_default', x.ref = (select p.default_workspace_network_id
                                        from public.profiles p where p.id = v_me),
               'is_favorite', exists (select 1 from public.workspace_favorites f2
                                       where f2.user_id = v_me and f2.workspace_network_id = x.ref),
               'audience_fields', coalesce((select jsonb_agg(s.field order by s.field)
                                              from public.account_field_audience_spaces s
                                             where s.user_id = v_me
                                               and s.workspace_network_id = x.ref), '[]'::jsonb))
             order by x.ref)
        from (select w0.network_id as ref
                from public.members m0 join public.workspaces w0 on w0.id = m0.workspace_id
               where m0.user_id = v_me
              union
              select f0.network_id from public.membership_facts f0
               where f0.user_id = v_me and f0.status <> 'tombstone'
              union
              select f1.workspace_network_id from public.workspace_favorites f1 where f1.user_id = v_me
              union
              select s.workspace_network_id from public.account_field_audience_spaces s where s.user_id = v_me
              union
              select p.default_workspace_network_id from public.profiles p
               where p.id = v_me and p.default_workspace_network_id is not null) x
        left join public.workspaces w on w.network_id = x.ref
        left join public.membership_facts f on f.user_id = v_me and f.network_id = x.ref
        left join lateral (select m1.status from public.members m1
                            where m1.workspace_id = w.id and m1.user_id = v_me
                            order by case m1.status when 'active' then 0 when 'paused' then 1
                                                    when 'pending' then 2 else 3 end
                            limit 1) m on true), '[]'::jsonb));
end;
$function$
