-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_category_save_v1(p_workspace_id uuid, p_request_id uuid, p_category jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.service_categories;
  v_label text;
  v_order int;
  v_constraint text;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'serviceCategories', 'not allowed to maintain the service categories', 'the service categories are off');
  if p_category is null or jsonb_typeof(p_category) <> 'object' then
    raise exception 'a service category is an object' using errcode = 'DKX04', detail = 'category_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_category::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'service_category_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_category ->> 'id', '') is not null then
    select * into v_row from public.service_categories where id = (p_category ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
  end if;
  v_label := case when p_category ? 'label' then btrim(coalesce(p_category ->> 'label', '')) else coalesce(v_row.label, '') end;
  v_order := coalesce((p_category ->> 'sort_order')::int, v_row.sort_order, 1000);
  if char_length(v_label) > 40 then
    raise exception 'the name of a service category is at most 40 characters' using errcode = 'DKX04', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'a service category has a name' using errcode = 'DKX04', detail = 'label_required';
  end if;
  if v_label <> '' and exists (
       select 1 from public.service_categories c
        where c.workspace_id = p_workspace_id and c.retired_at is null and lower(btrim(c.label)) = lower(v_label)
          and c.id is distinct from v_row.id) then
    raise exception 'another active service category has this name' using errcode = 'DKX04', detail = 'label_taken';
  end if;
  if p_category ?| array['variant', 'words', 'rules', 'room_ids', 'practitioner_ids'] then
    if not public.feature_effective(p_workspace_id, 'sessions') then
      raise exception 'an activity is of a business that gives sessions' using errcode = 'DKX04', detail = 'sessions_off';
    end if;
    v_row := public.service_category_activity(v_row, p_category);
  end if;
  begin
    if v_row.id is null then
      insert into public.service_categories (workspace_id, code, label, sort_order, variant, words, session_opens_days, session_closes_minutes, session_cancel_hours,
                                             session_late_cost, session_no_show_cost, session_min_participants,
                                             session_max_places, session_waiting_list, session_promote_until_minutes)
      values (p_workspace_id, 'c_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order, v_row.variant,
              coalesce(v_row.words, '{}'::jsonb), v_row.session_opens_days, v_row.session_closes_minutes, v_row.session_cancel_hours,
              v_row.session_late_cost, v_row.session_no_show_cost, v_row.session_min_participants,
              v_row.session_max_places, v_row.session_waiting_list, v_row.session_promote_until_minutes)
      returning * into v_row;
    else
      update public.service_categories
         set label = v_label, sort_order = v_order, variant = v_row.variant, words = v_row.words,
             session_opens_days = v_row.session_opens_days,
             session_closes_minutes = v_row.session_closes_minutes,
             session_cancel_hours = v_row.session_cancel_hours,
             session_late_cost = v_row.session_late_cost,
             session_no_show_cost = v_row.session_no_show_cost,
             session_min_participants = v_row.session_min_participants,
             session_max_places = v_row.session_max_places,
             session_waiting_list = v_row.session_waiting_list,
             session_promote_until_minutes = v_row.session_promote_until_minutes
       where id = v_row.id returning * into v_row;
    end if;
  exception when check_violation then
    -- the bounds of a rule stand once, on its column
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint like 'service_categories_session_%' then
      raise exception 'a booking rule is out of its bounds' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    raise;
  end;
  perform public.service_category_links(v_row, p_category);
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'label', v_row.label, 'sort_order', v_row.sort_order,
                              'built_in', v_row.built_in, 'retired', v_row.retired_at is not null,
                              'variant', v_row.variant, 'words', v_row.words, 'rules', public.service_category_rules(v_row),
                              'room_ids', (select coalesce(jsonb_agg(x.room_id order by x.room_id), '[]'::jsonb)
                                             from public.service_category_rooms x where x.category_id = v_row.id),
                              'practitioner_ids', (select coalesce(jsonb_agg(x.practitioner_id order by x.practitioner_id), '[]'::jsonb)
                                                     from public.service_category_practitioners x where x.category_id = v_row.id));
  return public.request_finish(p_workspace_id, p_request_id, 'service_category_save', v_digest, v_out);
end;
$function$
