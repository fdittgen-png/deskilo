-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_workspace_template_exact(p_workspace_id uuid, p_template_id uuid, p_groups text[], p_expected_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prior public.workspace_template_applications;
  v_version integer;
  v_result jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace applies a template';
  end if;
  if p_request_id is null then
    raise exception 'an application needs its request id';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text || p_request_id::text, 1658));
  select * into v_prior from public.workspace_template_applications
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_prior.id is not null then
    if v_prior.template_id = p_template_id and v_prior.groups = coalesce(p_groups, '{}') then
      return coalesce(v_prior.result, '{}'::jsonb)
             || jsonb_build_object('status', 'replayed', 'template_version', v_prior.template_version);
    end if;
    return jsonb_build_object('status', 'conflict', 'reason', 'request_id_reused');
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template';
  end if;
  select template_version into v_version from public.workspace_templates where id = p_template_id for share;
  if v_version is distinct from p_expected_version then
    return jsonb_build_object('status', 'stale', 'template_version', v_version);
  end if;
  v_result := public.apply_workspace_template(p_workspace_id, p_template_id, p_groups);
  update public.workspace_template_applications a
     set request_id = p_request_id, result = v_result
   where a.id = (select id from public.workspace_template_applications
                  where workspace_id = p_workspace_id and template_id = p_template_id and request_id is null
                  order by applied_at desc, created_datetime desc limit 1);
  return v_result || jsonb_build_object('status', 'applied', 'template_version', v_version);
end;
$function$
