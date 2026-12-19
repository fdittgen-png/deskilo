-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_policy_terms_v1(p_workspace_id uuid, p_request_id uuid, p_policy_id uuid, p_expected_version integer, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to administer the record policy', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_policy_id, p_expected_version, p_terms)::text);
  v_done jsonb;
  v_p public.retention_policies;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_terms', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then
    raise exception 'the terms are an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  select * into v_p from public.retention_policies p
   where p.id = p_policy_id and p.workspace_id = p_workspace_id for update;
  if v_p.id is null then
    raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
  end if;
  if v_p.version <> coalesce(p_expected_version, -1) then
    raise exception 'the policy changed since it was read' using errcode = 'DKO05', detail = 'policy_changed';
  end if;
  v_p.category := coalesce(p_terms ->> 'category', v_p.category);
  v_p.clock_start := coalesce(p_terms ->> 'clock_start', v_p.clock_start);
  v_p.end_action := coalesce(p_terms ->> 'end_action', v_p.end_action);
  if p_terms ? 'effective_from' then
    v_p.effective_from := (p_terms ->> 'effective_from')::date;
  end if;
  if v_p.category not in ('operational', 'sensitive') or v_p.clock_start not in ('last_contact', 'record_date')
     or v_p.end_action not in ('anonymise', 'erase', 'archive') then
    raise exception 'not a term of a retention policy' using errcode = 'DKX06', detail = 'terms';
  end if;
  if exists (select 1 from public.client_records r where r.retention_policy_id = v_p.id and r.category <> v_p.category) then
    raise exception 'the policy keeps records of another kind' using errcode = 'DKX06', detail = 'policy_in_use';
  end if;
  update public.retention_policies
     set category = v_p.category, clock_start = v_p.clock_start, end_action = v_p.end_action,
         effective_from = v_p.effective_from
   where id = v_p.id
  returning * into v_p;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_terms', v_digest,
                               jsonb_build_object('id', v_p.id, 'version', v_p.version));
end;
$function$
