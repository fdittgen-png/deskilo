-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_levels_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cat jsonb := public.setup_level_catalogue();
  v_flags jsonb;
  v_country text;
  v_current jsonb;
  v_chosen jsonb;
  v_preset jsonb;
  v_changes jsonb := '[]'::jsonb;
  v_gaps jsonb := '[]'::jsonb;
  v_on text[] := '{}';
  v_off text[] := '{}';
  v_switch_on text[];
  v_switch_off text[];
  v_process text;
  v_changed boolean;
  v_rank int;
  -- #3704 the additions named in the arguments: switched whole, after the levels
  v_states jsonb;
  v_want boolean;
  v_add_on text[] := '{}';
  v_add_off text[] := '{}';
  a jsonb;
  p jsonb;
  l jsonb;
  i int;
begin
  perform public.mcp_setup_arguments(p_args, public.setup_level_arguments());
  select coalesce(feature_flags, '{}'::jsonb), country_code into v_flags, v_country
    from public.workspaces where id = p_workspace_id;
  if not found then
    perform public.refuse('DKS02', '{"reason": "workspace_unknown"}'::jsonb, 'unknown workspace');
  end if;
  select coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_current
    from jsonb_array_elements(public.setup_current_levels(v_flags, v_country)) e;
  v_chosen := v_current;
  if p_args ? 'preset' then
    select pr->'levels' into v_preset from jsonb_array_elements(v_cat->'presets') pr
     where pr->>'preset' = p_args->>'preset';
    if v_preset is null then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'preset_unknown', 'preset', p_args->>'preset'),
        'unknown preset');
    end if;
    select v_chosen || coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_chosen
      from jsonb_array_elements(v_preset) e;
  end if;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    if p_args ? v_process then
      if public.setup_level_rank(v_process, p_args->>v_process) < 0 then
        perform public.refuse('DKS02', jsonb_build_object('reason', 'level_unknown', 'process', v_process,
          'level', p_args->>v_process), 'unknown level');
      end if;
      v_chosen := v_chosen || jsonb_build_object(v_process, p_args->>v_process);
    end if;
  end loop;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    v_rank := public.setup_level_rank(v_process, v_chosen->>v_process);
    v_changed := v_chosen->>v_process is distinct from v_current->>v_process;
    if v_changed then
      v_changes := v_changes || jsonb_build_array(jsonb_build_object(
        'process', v_process, 'from', v_current->>v_process, 'to', v_chosen->>v_process));
    end if;
    for l, i in select y.l, (y.o - 1)::int from jsonb_array_elements(p->'levels') with ordinality y(l, o) loop
      -- a level carries the needs of the levels below it: their features are on too
      if i <= v_rank then
        v_gaps := v_gaps || coalesce((
          select jsonb_agg(jsonb_build_object('process', v_process, 'level', l->>'level', 'needs', n))
            from jsonb_array_elements(l->'needs') n
           where public.setup_level_rank(n->>'process', v_chosen->>(n->>'process'))
                 < public.setup_level_rank(n->>'process', n->>'level')), '[]'::jsonb);
      end if;
      if v_changed then
        if i <= v_rank then
          v_on := v_on || array(select jsonb_array_elements_text(l->'features'));
        else
          v_off := v_off || array(select jsonb_array_elements_text(l->'features'));
        end if;
      end if;
    end loop;
  end loop;
  -- #3704 -- an addition named true or false is switched whole, whatever the levels carried; one already so is no
  -- change; one whose process stays below the level it needs is a gap, never applied; a value that is not a boolean
  -- is a gap too.
  select coalesce(jsonb_object_agg(e->>'addition', e->>'state'), '{}'::jsonb) into v_states
    from jsonb_array_elements(public.setup_current_additions(v_flags, v_country)) e;
  for a in select x from jsonb_array_elements(coalesce(v_cat->'additions', '[]'::jsonb)) x loop
    continue when not p_args ? (a->>'addition');
    if jsonb_typeof(p_args->(a->>'addition')) is distinct from 'boolean' then
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition', 'needs', 'true or false'));
      continue;
    end if;
    v_want := (p_args->>(a->>'addition'))::boolean;
    if v_want and public.setup_level_rank(a->>'process', v_chosen->>(a->>'process'))
                  < public.setup_level_rank(a->>'process', a->>'needs')
       -- the feature standing in for that level (the door tablet: sessions) keeps the addition offered while it is on
       -- after the change: stored on or switched on by a level, and not switched off by one (off wins, as in the app)
       and not (a ? 'or_feature'
                and (public.feature_raw(v_flags, a->>'or_feature') or (a->>'or_feature') = any (v_on))
                and not (a->>'or_feature') = any (v_off)) then
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition',
        'needs', jsonb_build_object('process', a->>'process', 'level', a->>'needs')));
      continue;
    end if;
    if v_want then
      v_add_on := v_add_on || array(select jsonb_array_elements_text(a->'features'));
    else
      v_add_off := v_add_off || array(select jsonb_array_elements_text(a->'features'));
    end if;
  end loop;
  v_on := array(select f from unnest(v_on) f where not f = any (v_add_off)) || v_add_on;
  v_off := array(select f from unnest(v_off) f where not f = any (v_add_on)) || v_add_off;
  v_switch_on := array(select f from unnest(v_on) with ordinality u(f, o)
                        where not public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                        group by f order by min(o));
  v_switch_off := array(select f from unnest(v_off) with ordinality u(f, o)
                         where public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                         group by f order by min(o));
  return jsonb_build_object(
    'current', public.setup_current_levels(v_flags, v_country),
    'changes', v_changes,
    'switch_on', to_jsonb(v_switch_on),
    'switch_off', to_jsonb(v_switch_off),
    'gaps', v_gaps,
    'ready_to_apply', jsonb_array_length(v_gaps) = 0 and cardinality(v_switch_on) + cardinality(v_switch_off) > 0,
    -- off wins over on, as in the app's delta
    'flags', coalesce((select jsonb_object_agg(f, true) from unnest(v_switch_on) f), '{}'::jsonb)
             || coalesce((select jsonb_object_agg(f, false) from unnest(v_switch_off) f), '{}'::jsonb),
    'expected', coalesce((select jsonb_object_agg(f, public.feature_raw(v_flags, f))
                            from unnest(v_switch_on || v_switch_off) f), '{}'::jsonb),
    'revision', md5(v_flags::text));
end;
$function$
