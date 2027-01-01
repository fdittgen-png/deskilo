-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_change_set(p_to uuid, p_snapshot jsonb, p_entities text[], p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_dst jsonb;
  v_src_ws jsonb := coalesce(p_snapshot->'workspace', '{}'::jsonb);
  v_src_t jsonb := coalesce(p_snapshot->'tables', '{}'::jsonb);
  v_e jsonb;
  v_k text;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_row jsonb;
  v_other jsonb;
  v_cmp jsonb;
  v_after jsonb;
  v_key text;
  v_r record;
  v_has_default boolean;
  v_fence jsonb;
  v_plan jsonb;
begin
  if p_mode not in ('mirror', 'merge') then
    raise exception 'unknown change-set mode %', p_mode using errcode = 'DKN02';
  end if;
  -- a rate of a part that is not taken does not come along
  v_fence := public.configuration_source_fence(p_to, case when 'vat' = any (p_entities) then p_snapshot else p_snapshot #- '{tables,vat_rates}' end);
  v_src_ws := coalesce(v_fence->'configuration'->'workspace', '{}'::jsonb);
  v_src_t := coalesce(v_fence->'configuration'->'tables', '{}'::jsonb);
  if p_mode = 'merge' and v_src_t ? 'floor_plan' then
    v_plan := public.configuration_plan_here(p_to, v_src_t->'floor_plan', v_src_t);
    v_src_t := v_src_t || jsonb_build_object('floor_plan', v_plan->'plan');
  end if;
  v_dst := public.configuration_state_of(p_to, p_entities);
  v_has_default := exists (select 1 from jsonb_array_elements(coalesce(v_dst->'tables'->'vat_rates', '[]'::jsonb)) d
                            where coalesce((d.value->>'is_default')::boolean, false));

  for v_e in select value from jsonb_array_elements(public.deployable_entities()) loop
    if not ((v_e->>'key') = any (p_entities)) then continue; end if;
    v_items := '[]'::jsonb;

    for v_k in select jsonb_array_elements_text(v_e->'workspace_keys') loop
      -- A merge writes only the keys the snapshot carries.
      if not v_src_ws ? v_k and (p_mode = 'merge' or p_snapshot->'workspace' ? v_k) then continue; end if;
      v_after := v_src_ws->v_k;
      if p_mode = 'merge' and v_k = 'feature_flags' then
        v_after := public.configuration_features_here(p_to, v_after, p_mode);
      end if;
      -- what the business said it is stays: the import keeps it, so the preview says so
      if v_k like 'business\_%' and (coalesce(v_src_ws->>'business_kind', '') = ''
           or p_mode = 'merge' and coalesce(public.setup_main_kind(p_to), '') <> '') then
        if v_k = 'business_kind' and coalesce(v_after #>> '{}', '') not in ('', v_dst->'workspace'->>'business_kind') then
          v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
            'before', v_dst->'workspace'->v_k, 'after', v_dst->'workspace'->v_k, 'attention', true, 'reason', 'kept_here');
        end if;
        continue;
      end if;
      -- and so do its place in VAT and its language
      if p_mode = 'merge' and public.configuration_identity_kept(p_to, v_src_ws, v_k) then
        if v_k <> 'tax_exemption_reason' and coalesce(v_after #>> '{}', '') <> '' then
          v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
            'before', v_dst->'workspace'->v_k, 'after', v_dst->'workspace'->v_k, 'attention', true, 'reason', 'kept_here');
        end if;
        continue;
      end if;
      if v_k = 'lexicon' then
        v_after := public.imported_lexicon(v_dst->'workspace'->'lexicon', v_after, p_mode);
      end if;
      if v_k = 'branding' then
        v_after := public.imported_branding(v_dst->'workspace'->'branding', v_after, p_mode);
      end if;
      if v_after is distinct from (v_dst->'workspace'->v_k) then
        v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
          'before', v_dst->'workspace'->v_k, 'after', v_after, 'attention', false);
      end if;
    end loop;

    if (v_e->>'key') = 'floor_plan' then
      for v_r in select s.key, s.data, d.data as other
                   from public.floor_plan_rows(v_src_t->'floor_plan') s
                   left join public.floor_plan_rows(v_dst->'tables'->'floor_plan') d on d.key = s.key loop
        if v_r.other is null then
          v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'add', 'key', v_r.key,
            'before', null, 'after', v_r.data, 'attention', false);
        elsif p_mode = 'mirror' then
          if v_r.other <> v_r.data then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_r.key,
              'before', v_r.other, 'after', v_r.data, 'attention', false);
          end if;
        else
          -- A blank background and an absent key leave the target's alone.
          v_cmp := v_r.data;
          if coalesce(v_cmp->>'background', '') = '' then v_cmp := v_cmp - 'background'; end if;
          if not (v_r.other @> v_cmp) then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_r.key,
              'before', v_r.other, 'after', v_r.data, 'attention', false);
          end if;
        end if;
      end loop;
      if p_mode = 'mirror' then
        for v_r in select d.key, d.data from public.floor_plan_rows(v_dst->'tables'->'floor_plan') d
                   where not exists (select 1 from public.floor_plan_rows(v_src_t->'floor_plan') s where s.key = d.key) loop
          v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_r.key,
            'before', v_r.data, 'after', null, 'attention', false);
        end loop;
      end if;
    else
      for v_k in select jsonb_array_elements_text(v_e->'tables') loop
        if p_mode = 'merge' and not v_src_t ? v_k then continue; end if;
        -- the import leaves alone what the source does not carry at all
        if not v_src_t ? v_k and (v_k in ('business_settings', 'workspace_setup_journeys', 'session_settings') or exists (
             select 1 from jsonb_array_elements(public.configuration_row_spec()) s where s.value->>'table' = v_k)) then continue; end if;
        if v_k = 'session_settings' then
          v_items := v_items || public.configuration_session_weeks(p_to, v_src_t->v_k, p_mode, false);
          continue;
        end if;
        if v_k = 'workspace_setup_journeys' then
          v_items := v_items || public.configuration_setup_items(p_to, v_src_t->v_k);
          continue;
        end if;
        if public.configuration_rows_keyed(v_src_t->v_k) then
          v_items := v_items || public.configuration_rows_items_beside(p_to, v_k, v_src_t->v_k, p_mode, v_src_t);
          continue;
        end if;

        -- A fee schedule is one setting: compared and replaced whole.
        if p_mode = 'merge' and v_k = 'fee_bands' then
          if jsonb_array_length(coalesce(v_src_t->'fee_bands', '[]'::jsonb)) > 0
             and (select jsonb_agg(b.value order by (b.value->>'from_pct')::int) from jsonb_array_elements(v_src_t->'fee_bands') b)
                 is distinct from
                 (select jsonb_agg(b.value order by (b.value->>'from_pct')::int) from jsonb_array_elements(coalesce(v_dst->'tables'->'fee_bands', '[]'::jsonb)) b) then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'replace', 'key', 'fee_bands',
              'before', v_dst->'tables'->'fee_bands', 'after', v_src_t->'fee_bands',
              'attention', jsonb_array_length(coalesce(v_dst->'tables'->'fee_bands', '[]'::jsonb)) > 0,
              'reason', 'fee_schedule_replaced_whole');
          end if;
          continue;
        end if;

        for v_row in select value from jsonb_array_elements(coalesce(v_src_t->v_k, '[]'::jsonb)) loop
          v_key := public.entity_row_key(v_k, v_row);
          v_other := null;
          select value into v_other from jsonb_array_elements(coalesce(v_dst->'tables'->v_k, '[]'::jsonb)) o
           where public.entity_row_key(v_k, o.value) = v_key limit 1;
          if v_other is null then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'add', 'key', v_key,
              'before', null, 'after', v_row, 'attention', false);
          elsif p_mode = 'mirror' then
            -- a row that does not speak of its tax rate leaves the one that stands here
            if (v_other - case when v_row ? 'vat_rate' then '' else 'vat_rate' end) <> v_row then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,
                'before', v_other, 'after', v_row, 'attention', false);
            end if;
          elsif (v_e->>'merge_policy') <> 'additive' then
            v_cmp := v_row;
            if v_k = 'vat_rates' and v_has_default then v_cmp := v_cmp - 'is_default'; end if;
            if not (v_other @> v_cmp) then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,
                'before', v_other, 'after', v_row, 'attention', false);
            end if;
          end if;
        end loop;

        if p_mode = 'mirror' then
          for v_row in select value from jsonb_array_elements(coalesce(v_dst->'tables'->v_k, '[]'::jsonb)) loop
            v_key := public.entity_row_key(v_k, v_row);
            if not exists (select 1 from jsonb_array_elements(coalesce(v_src_t->v_k, '[]'::jsonb)) s
                            where public.entity_row_key(v_k, s.value) = v_key) then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_key,
                'before', v_row, 'after', null, 'attention', false);
            end if;
          end loop;
        end if;
      end loop;
    end if;

    -- a number series that could issue a number twice is refused by the import: said here, before anybody applies it
    if (v_e->'tables') ? 'number_sequences' then
      select coalesce(jsonb_agg(i.value || case
               when i.value->>'op' = 'remove' then '{}'::jsonb
               when not public.number_sequence_pair_valid(i.value#>>'{after,date_part}', i.value#>>'{after,reset}')
                 then '{"attention": true, "reason": "number_pair"}'::jsonb
               when q.next_value > 1
                    and public.number_sequence_date_rank(coalesce(i.value#>>'{after,date_part}', q.date_part)) < public.number_sequence_date_rank(q.date_part)
                    and coalesce(i.value#>>'{after,prefix}', q.prefix) = q.prefix
                    and coalesce(i.value#>>'{after,suffix}', q.suffix) = q.suffix
                 then '{"attention": true, "reason": "number_date"}'::jsonb
               else '{}'::jsonb end order by i.ord), '[]'::jsonb)
        into v_items
        from jsonb_array_elements(v_items) with ordinality i(value, ord)
        left join public.number_sequences q on q.workspace_id = p_to and q.journal = i.value#>>'{after,journal}';
    end if;

    v_out := v_out || jsonb_build_object('key', v_e->>'key', 'kind', v_e->>'kind',
      'group', v_e->>'group', 'merge_policy', v_e->>'merge_policy', 'items', v_items);
  end loop;
  return jsonb_build_object('mode', p_mode, 'entities', v_out, 'refused', (
    select coalesce(jsonb_agg(r.value order by r.ordinality), '[]'::jsonb) from jsonb_array_elements(v_fence->'refused') with ordinality r
     where r.value->>'entity' = any (p_entities)),
    'lost', public.configuration_rows_lost(p_to, (select coalesce(jsonb_object_agg(t.key, t.value), '{}'::jsonb) from jsonb_each(v_src_t) t
      where t.key = 'vat_rates' or exists (select 1 from jsonb_array_elements(public.deployable_entities()) e
        where e.value->>'key' = any (p_entities) and e.value->'tables' ? t.key)), p_mode)
      || case when 'floor_plan' = any (p_entities) then coalesce(v_plan->'lost', '[]'::jsonb) else '[]'::jsonb end);
end;
$function$
