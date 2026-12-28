-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.work_hours_provenance(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_keys constant text[] := array['work_start_minutes', 'half_boundary_minutes',
    'work_end_minutes', 'half_day_hours', 'full_day_hours'];
  v_rules jsonb;
  v_current jsonb;
  v_tpl_rules jsonb;
  v_name text;
  v_key text;
  v_version int;
begin
  if auth.uid() is null or not public.is_member_of(p_workspace_id) then
    raise exception 'not a member of this workspace';
  end if;
  select coalesce(booking_rules, '{}'::jsonb) into v_rules
    from public.workspaces where id = p_workspace_id;
  select coalesce(jsonb_object_agg(k, v_rules->k), '{}'::jsonb) into v_current
    from unnest(v_keys) k where v_rules ? k;

  select (public.workspace_template_read(t.id, p_workspace_id)).name, a.template_key, a.template_version,
         (select coalesce(jsonb_object_agg(k, t.configuration->'workspace'->'booking_rules'->k), '{}'::jsonb)
            from unnest(v_keys) k
           where coalesce(t.configuration->'workspace'->'booking_rules', '{}'::jsonb) ? k)
    into v_name, v_key, v_version, v_tpl_rules
    from public.workspace_template_applications a
    join public.workspace_templates t on t.id = a.template_id
   where a.workspace_id = p_workspace_id
     and 'booking_rules' = any (a.entities)
   order by a.applied_at desc
   limit 1;
  if v_tpl_rules = '{}'::jsonb then
    v_tpl_rules := null;
  end if;

  return jsonb_build_object(
    'state', case
      when v_tpl_rules is not null and v_current = v_tpl_rules then 'template'
      when v_current = '{}'::jsonb then 'default'
      else 'workspace' end,
    'template', case when v_tpl_rules is null then null else jsonb_build_object(
      'name', v_name, 'key', v_key, 'version', v_version, 'values', v_tpl_rules) end);
end $function$
