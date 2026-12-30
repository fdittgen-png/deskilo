-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_save_v1(p_workspace_id uuid, p_group_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := array['name', 'purpose', 'link', 'audience', 'in_use'];
  v_digest text;
  v_done jsonb;
  v_row public.workspace_whatsapp_groups;
  v_held jsonb := '{"purpose": "", "audience": {"kind": "everybody"}, "in_use": true}'::jsonb;
  v_will jsonb;
  v_notes jsonb;
  v_kind text;
  v_ref uuid;
  v_roles text[] := '{}';
  v_own uuid[] := '{}';
  v_problem text;
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, '{}'::jsonb, p_group_id is null);
  v_digest := md5(coalesce(p_group_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'whatsapp_group_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  -- the business first: its row follows the marked group, and the save of the settings holds it first as well
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if p_group_id is not null then
    select * into v_row from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'there is no such group' using errcode = 'DKX02', detail = 'whatsapp_group_unknown';
    end if;
    v_held := public.whatsapp_group_values(v_row);
  end if;
  v_will := v_held || public.whatsapp_group_sent(p_changes);
  if v_row.id is not null then
    perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held || jsonb_build_object('value_changes', v_row.value_changes),
                                       v_held || public.whatsapp_group_sent(p_seen), v_will, v_held, '{}'::jsonb);
  end if;
  v_kind := v_will -> 'audience' ->> 'kind';
  v_problem := case
    when char_length(coalesce(v_will ->> 'name', '')) not between 1 and 80 then 'name_malformed'
    when char_length(coalesce(v_will ->> 'purpose', '')) > 300 then 'purpose_malformed'
    when jsonb_typeof(v_will -> 'in_use') is distinct from 'boolean' then 'in_use_malformed'
    when coalesce(v_kind, '') not in ('everybody', 'roles', 'activity', 'class', 'course', 'site') then 'audience_malformed'
    -- a link that stands already is not judged again
    when v_will -> 'link' is distinct from v_held -> 'link' and not public.whatsapp_link_ok(v_will ->> 'link') then 'whatsapp_link_malformed'
    when v_row.id is null and not v_will ? 'link' then 'whatsapp_link_malformed' end;
  -- for whom is judged when it changes: a group whose class was deleted can still be renamed or switched off
  if v_problem is null and v_will -> 'audience' is distinct from v_held -> 'audience' then
    begin
      if v_kind = 'roles' then
        select coalesce(array_agg(r) filter (where r in ('owner', 'co_owner', 'admin', 'member')), '{}'),
               coalesce(array_agg(r::uuid) filter (where r not in ('owner', 'co_owner', 'admin', 'member')), '{}')
          into v_roles, v_own from jsonb_array_elements_text(v_will -> 'audience' -> 'roles') r;
        if cardinality(v_roles) + cardinality(v_own) = 0
           or (select count(*) from public.workspace_roles r where r.workspace_id = p_workspace_id and r.id = any (v_own)) <> cardinality(v_own) then
          v_problem := 'audience_unknown';
        end if;
      elsif v_kind <> 'everybody' then
        v_ref := (v_will -> 'audience' ->> 'id')::uuid;
        if not (case v_kind
             when 'activity' then exists (select 1 from public.service_categories x where x.workspace_id = p_workspace_id and x.id = v_ref)
             when 'class' then exists (select 1 from public.services x where x.workspace_id = p_workspace_id and x.id = v_ref)
             when 'course' then exists (select 1 from public.session_course_series x where x.workspace_id = p_workspace_id and x.id = v_ref)
             else exists (select 1 from public.sites x where x.workspace_id = p_workspace_id and x.id = v_ref) end) then
          v_problem := 'audience_unknown';
        end if;
      end if;
    exception when data_exception then
      v_problem := 'audience_malformed';
    end;
  end if;
  if v_problem is not null then
    raise exception 'the WhatsApp group is not valid: %', v_problem using errcode = 'DKX02', detail = v_problem;
  end if;
  select coalesce(jsonb_object_agg(e.key, jsonb_build_object('at', public.business_now(p_workspace_id), 'by', auth.uid())), '{}'::jsonb) into v_notes
    from jsonb_each(v_will) e where v_row.id is not null and e.value is distinct from v_held -> e.key;
  if v_row.id is null then
    insert into public.workspace_whatsapp_groups (workspace_id, name, purpose, link, in_use, sort_order)
    values (p_workspace_id, v_will ->> 'name', v_will ->> 'purpose', v_will ->> 'link', (v_will ->> 'in_use')::boolean,
            (select coalesce(max(g.sort_order), -1) + 1 from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id))
    returning id into p_group_id;
  end if;
  if v_will -> 'audience' is distinct from v_held -> 'audience' then
    delete from public.workspace_whatsapp_group_roles gr where gr.group_id = p_group_id;
    insert into public.workspace_whatsapp_group_roles (workspace_id, group_id, role_id) select p_workspace_id, p_group_id, r from unnest(v_own) r;
    update public.workspace_whatsapp_groups g
       set audience = v_kind, base_roles = v_roles,
           category_id = case when v_kind = 'activity' then v_ref end, service_id = case when v_kind = 'class' then v_ref end,
           course_series_id = case when v_kind = 'course' then v_ref end, site_id = case when v_kind = 'site' then v_ref end
     where g.id = p_group_id;
  end if;
  if v_row.id is not null then
    update public.workspace_whatsapp_groups g
       set name = v_will ->> 'name', purpose = v_will ->> 'purpose', link = v_will ->> 'link', in_use = (v_will ->> 'in_use')::boolean,
           value_changes = g.value_changes || v_notes
     where g.id = p_group_id;
  end if;
  -- the answer is kept for a repeated request, so it holds no link
  return public.request_finish(p_workspace_id, p_request_id, 'whatsapp_group_save', v_digest, jsonb_build_object('id', p_group_id,
    'became_restricted', coalesce(v_row.audience = 'everybody' and v_row.link <> '' and v_kind <> 'everybody', false)));
end;
$function$
