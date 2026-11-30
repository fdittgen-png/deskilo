-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_workspace_as_template_once(p_workspace_id uuid, p_key text, p_name text, p_description text, p_visibility text, p_tags text[], p_groups text[], p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_args text := md5(jsonb_build_array(p_key, p_name, coalesce(p_description, ''), p_visibility,
                                       to_jsonb(coalesce(p_tags, '{}')), to_jsonb(p_groups))::text);
  v_prior public.workspace_templates;
  v_id uuid;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner publishes a template from a workspace';
  end if;
  if p_request_id is null then
    raise exception 'a publication needs its request id';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text || p_request_id::text, 16582));
  select * into v_prior from public.workspace_templates
   where owner_workspace_id = p_workspace_id and publish_request_id = p_request_id;
  if v_prior.id is not null then
    if v_prior.publish_args = v_args then
      return jsonb_build_object('status', 'replayed', 'template_id', v_prior.id,
                                'template_version', v_prior.template_version);
    end if;
    return jsonb_build_object('status', 'conflict', 'reason', 'request_id_reused');
  end if;
  v_id := public.save_workspace_as_template(p_workspace_id, p_key, p_name, p_description,
                                            p_visibility, p_tags, p_groups);
  update public.workspace_templates
     set publish_request_id = p_request_id, publish_args = v_args
   where id = v_id;
  return jsonb_build_object('status', 'published', 'template_id', v_id,
    'template_version', (select template_version from public.workspace_templates where id = v_id));
end;
$function$
