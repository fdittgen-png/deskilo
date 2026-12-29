-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the previews of a changed group and of a moved item answer more keys; an app of the last release reads the ones it knows)
--
-- Whoever changes a group sees before saving which items change, from which value to which, which keep their own, and which cannot
-- change and why. The two cores collect a line per item and parameter while they preview; saving answers as before, so what is kept
-- for a repeated request does not grow. A line holds words, never an id, and no price or VAT rate for whoever may not see the finances.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;

-- One line of a preview: what happens to one parameter of one item. The levels are looked through from the nearest on; the two halves
-- of a factor both answer the whole number ("6", "1/3"), because neither says anything alone.
create function public.item_group_preview_row(p_item public.services, p_param text, p_what text, p_old jsonb[], p_new jsonb[], p_reason text)
returns jsonb language plpgsql immutable set search_path to 'public' as $fn$
declare
  v_stem text := substring(p_param from '^(.*_factor)_(num|den)$');
  v_values jsonb[] := array[]::jsonb[];
  v_levels jsonb[];
  v_num jsonb;
  v_den jsonb;
begin
  for n in 1 .. 2 loop
    v_levels := case when n = 1 then p_old else p_new end;
    if v_stem is null then
      v_values[n] := public.item_chain_pick(v_levels, p_param);
    else
      v_num := public.item_chain_pick(v_levels, v_stem || '_num');
      v_den := public.item_chain_pick(v_levels, v_stem || '_den');
      v_values[n] := case when v_num is null or v_den is null then null
                          when v_den = '1'::jsonb then to_jsonb(v_num #>> '{}')
                          else to_jsonb((v_num #>> '{}') || '/' || (v_den #>> '{}')) end;
    end if;
  end loop;
  return jsonb_build_object('item_id', p_item.id, 'item', p_item.name, 'parameter', p_param, 'what', p_what,
    'old', v_values[1], 'new', v_values[2], 'reason', p_reason);
end;
$fn$;

-- The lines of a preview as they are answered: at most two hundred, those that cannot change first, then those that change, then those
-- that keep their own, each by the item's name; "rows_left" counts the others. An id or a code becomes the name it stands for (a unit
-- keeps its code beside it, which the app may have a translation for), and a value only the finances may see is left out.
create function public.item_group_preview_rows(p_workspace_id uuid, p_rows jsonb[])
returns jsonb language sql stable security definer set search_path to 'public' as $fn$
  with sees as (
    select public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'viewFinances') as money
  ), named as (
    select r, row_number() over (order by array_position(array['cannot', 'changes', 'keeps_own'], r ->> 'what'),
                                          lower(r ->> 'item'), r ->> 'item_id', array_position(public.item_group_params(), r ->> 'parameter')) as n
      from unnest(p_rows) r
  ), told as (
    select n, case
        when public.item_group_param_finance(r ->> 'parameter') and not (select money from sees)
          then (r - 'old' - 'new') || '{"hidden": true}'::jsonb
        when r ->> 'parameter' in ('vat_rate_id', 'default_purchase_vat_rate_id') then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', v.label, 'percent', trim_scale(v.percent)) from public.vat_rates v where v.workspace_id = p_workspace_id and v.id::text = r ->> 'old'),
          'new', (select jsonb_build_object('name', v.label, 'percent', trim_scale(v.percent)) from public.vat_rates v where v.workspace_id = p_workspace_id and v.id::text = r ->> 'new'))
        when r ->> 'parameter' = 'till_category' then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', c.name) from public.till_categories c where c.workspace_id = p_workspace_id and c.code = r ->> 'old'),
          'new', (select jsonb_build_object('name', c.name) from public.till_categories c where c.workspace_id = p_workspace_id and c.code = r ->> 'new'))
        when r ->> 'parameter' in ('inventory_unit', 'default_purchase_unit', 'default_sale_unit', 'default_receive_unit') then r || jsonb_build_object(
          'old', (select jsonb_build_object('code', u.code, 'name', u.label) from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = r ->> 'old'),
          'new', (select jsonb_build_object('code', u.code, 'name', u.label) from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = r ->> 'new'))
        when r ->> 'parameter' = 'deposit_item_id' then r || jsonb_build_object(
          'old', (select jsonb_build_object('name', s.name) from public.services s where s.workspace_id = p_workspace_id and s.id::text = r ->> 'old'),
          'new', (select jsonb_build_object('name', s.name) from public.services s where s.workspace_id = p_workspace_id and s.id::text = r ->> 'new'))
        else r end as line
      from named where n <= 200
  )
  select jsonb_build_object('rows', coalesce((select jsonb_agg(line order by n) from told), '[]'::jsonb),
                            'rows_left', greatest(coalesce(array_length(p_rows, 1), 0) - 200, 0));
$fn$;

revoke execute on function public.item_group_preview_row(public.services, text, text, jsonb[], jsonb[], text) from public, anon, authenticated;
revoke execute on function public.item_group_preview_rows(uuid, jsonb[]) from public, anon, authenticated;

select pg_temp.patch('public.item_group_save_core(uuid, uuid, uuid, uuid, integer, jsonb, jsonb, boolean)', array[
  array['  v_pre_parent uuid;
', '  v_pre_parent uuid;
  v_rows jsonb[] := array[]::jsonb[];
'],
  array['if v_after is not null and v_after is distinct from v_before then v_keep[v_idx] := v_keep[v_idx] + 1; end if;',
    'if v_after is not null and v_after is distinct from v_before then
            v_keep[v_idx] := v_keep[v_idx] + 1;
            if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, ''keeps_own'', array[to_jsonb(i)], v_lv_after, null); end if;
          end if;'],
  array['          if v_reason is null then
', '          if p_dry then
            v_rows := v_rows || public.item_group_preview_row(i, v_param, case when v_reason is null then ''changes'' else ''cannot'' end,
                                                              array[to_jsonb(i)], v_lv_after, v_reason);
          end if;
          if v_reason is null then
'],
  array['jsonb_build_object(''item_id'', i.id, ''parameter'', v_param, ''reason'', v_reason);', '(jsonb_build_object(''item_id'', i.id, ''parameter'', v_param, ''reason'', v_reason)
              || case when p_dry then jsonb_build_object(''item'', i.name) else ''{}''::jsonb end);'],
  array['          if v_after is distinct from v_before then v_keep[v_idx] := v_keep[v_idx] + 1; end if;',
    '          if v_after is distinct from v_before then
            v_keep[v_idx] := v_keep[v_idx] + 1;
            if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, ''keeps_own'', array[to_jsonb(i)], v_lv_after, null); end if;
          end if;'],
  array['        elsif v_after is distinct from v_before then
', '        elsif v_after is distinct from v_before then
          if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, ''changes'', v_lv_before, v_lv_after, null); end if;
'],
  array['''skipped'', v_skipped);
  if p_dry then
', '''skipped'', v_skipped);
  if p_dry then
    v_result := v_result || public.item_group_preview_rows(p_workspace_id, v_rows);
']
]);

select pg_temp.patch('public.item_group_assign_core(uuid, uuid, uuid, uuid, integer, uuid, boolean)', array[
  array['  v_pre_group uuid;
', '  v_pre_group uuid;
  v_rows jsonb[] := array[]::jsonb[];
'],
  array['        if v_reason is null then
', '        if p_dry then
          v_rows := v_rows || public.item_group_preview_row(i, v_param, case when v_reason is null then ''changes'' else ''cannot'' end,
                                                            array[to_jsonb(i)], v_lv_after, v_reason);
        end if;
        if v_reason is null then
'],
  array['jsonb_build_object(''item_id'', i.id, ''parameter'', v_param, ''reason'', v_reason);', '(jsonb_build_object(''item_id'', i.id, ''parameter'', v_param, ''reason'', v_reason)
            || case when p_dry then jsonb_build_object(''item'', i.name) else ''{}''::jsonb end);'],
  array['        end if;
      end if;
    elsif (', '        end if;
      elsif p_dry and v_param = any (i.group_overrides) and v_after is not null and v_after is distinct from v_before then
        v_rows := v_rows || public.item_group_preview_row(i, v_param, ''keeps_own'', array[to_jsonb(i)], v_lv_after, null);
      end if;
    elsif ('],
  array['and v_after is distinct from v_before then
      v_aff := v_aff + 1;
', 'and v_after is distinct from v_before then
      if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, ''changes'', v_lv_before, v_lv_after, null); end if;
      v_aff := v_aff + 1;
    elsif p_dry and v_after is distinct from v_before then
      v_rows := v_rows || public.item_group_preview_row(i, v_param, ''keeps_own'', array[to_jsonb(i)], v_lv_after, null);
'],
  array['''skipped'', v_skipped);
  if p_dry then
', '''skipped'', v_skipped);
  if p_dry then
    v_result := v_result || public.item_group_preview_rows(p_workspace_id, v_rows);
']
]);

select public.set_deskilo_schema_version(1519);
