-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_flags_write(p_workspace uuid, p_flags jsonb, p_expected jsonb, p_source jsonb, p_request uuid DEFAULT NULL::uuid, p_replace boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_word text;
  v_key text;
  v_value jsonb;
  v_current jsonb;
  v_next jsonb;
  v_changed jsonb;
  v_stale text[];
begin
  if p_flags is null or jsonb_typeof(p_flags) <> 'object' then
    raise exception 'feature flags must be an object' using errcode = 'DKN02', detail = 'feature_flags';
  end if;
  if p_expected is not null and jsonb_typeof(p_expected) <> 'object' then
    raise exception 'expected feature flags must be an object' using errcode = 'DKN02', detail = 'feature_flags';
  end if;
  for v_word, v_key, v_value in
    select '', f.key, f.value from jsonb_each(p_flags) f
    union all select 'expected ', x.key, x.value from jsonb_each(coalesce(p_expected, '{}'::jsonb)) x loop
    if v_key !~ '^[A-Za-z][A-Za-z0-9]{0,63}$' then
      raise exception 'unknown feature key %', v_key using errcode = 'DKN02', detail = 'feature_key';
    end if;
    if jsonb_typeof(v_value) <> 'boolean' then
      raise exception '%feature % must be true or false', v_word, v_key using errcode = 'DKN02', detail = 'feature_flags';
    end if;
  end loop;

  -- The lock is the atomicity: the comparison and the merge happen on the same row version, and a concurrent writer waits here.
  select coalesce(feature_flags, '{}'::jsonb) into v_current from public.workspaces where id = p_workspace for update;
  if not found then
    raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace';
  end if;
  if p_expected is not null then
    select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_stale
      from jsonb_each(p_expected) e
     where public.feature_raw(v_current, e.key) is distinct from (e.value)::boolean;
    if cardinality(v_stale) > 0 then
      -- the same write again: the row already holds every value it writes, so its answer is the row
      if not exists (select 1 from jsonb_each(p_flags) f
                      where public.feature_raw(v_current, f.key) is distinct from (f.value)::boolean) then
        return v_current;
      end if;
      raise exception using
        errcode = 'DK409',
        message = format('the features changed since they were read: %s', array_to_string(v_stale, ', '));
    end if;
  end if;

  update public.workspaces
     set feature_flags = case when p_replace then p_flags else v_current || p_flags end
   where id = p_workspace
  returning feature_flags into v_next;

  -- compared as resolved: a stored "off" where nothing was stored and nothing was on is no change a person would see
  select jsonb_object_agg(n.key, jsonb_build_object(
           'before', v_current -> n.key, 'before_present', v_current ? n.key,
           'after', v_next -> n.key, 'after_present', v_next ? n.key)) into v_changed
    from jsonb_each(public.resolved_feature_flags(v_next)) n
    left join jsonb_each(public.resolved_feature_flags(v_current)) o on o.key = n.key
   where n.value is distinct from coalesce(o.value, 'false'::jsonb);
  if v_changed is not null then
    -- a request that already left its row (sent again after somebody else changed the switches) gets a number of its own
    if p_request is null or exists (select 1 from public.configuration_choice_events e
                                     where e.workspace_id = p_workspace and e.request_id = p_request and e.stage = 'flags') then
      p_request := gen_random_uuid();
    end if;
    insert into public.configuration_choice_events
      (workspace_id, request_id, stage, outcome, actor_user_id, source, changed, target_fingerprint)
    values (p_workspace, p_request, 'flags', 'applied', auth.uid(), p_source, v_changed, md5(v_next::text));
  end if;
  return v_next;
end $function$
