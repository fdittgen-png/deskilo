-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a check widened; two functions restated)
--
-- #4554 -- the till's cash reasons keep every word an owner typed in the old setting `counter.cash_reasons`:
--   * counter_cash_reasons.name    up to 200 characters (the setting's own limit), so a word longer than 60 is kept whole.
--   * counter_cash_reasons_seed    the words of the setting become reasons: a word longer than 60 is kept whole, a word typed
--                                  twice is one reason, and words alike in their first 36 characters get codes of their own
--                                  (the second <code>_2), as a reason saved by hand does. 0999 carries the same body.
--   * counter_cash_reason_save_v1  a name typed now has up to 60 characters; a longer name kept from the setting stays as it
--                                  is when the reason's other fields are saved. Restated from its live definition (1025).

-- audience: all row readers
alter table public.counter_cash_reasons drop constraint counter_cash_reasons_name_check,
  add constraint counter_cash_reasons_name_check check (name is null or char_length(btrim(name)) between 1 and 200);

-- A business's reasons: the built-in ones it lacks, then every word of its old setting that is none of them, kept whole
-- (up to the setting's 200 characters); a word typed twice is one reason, and words alike at the start get codes of their own.
-- restates 0999: the seed 0999 now carries, every word of the setting kept
create or replace function public.counter_cash_reasons_seed(p_workspace_id uuid, p_words text)
returns void language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_word text;
  v_slug text;
  v_base text;
  v_code text;
  v_n integer;
  v_position integer := 100;
begin
  insert into public.counter_cash_reasons (workspace_id, code, builtin, processes, sort_order)
  select p_workspace_id, b.code, true, b.processes, b.sort_order from public.counter_cash_reasons_builtin() b
  on conflict (workspace_id, code) do nothing;
  foreach v_word in array coalesce(string_to_array(p_words, ','), '{}') loop
    v_word := btrim(v_word);
    continue when v_word = '';
    v_slug := coalesce(nullif(btrim(regexp_replace(lower(v_word), '[^a-z0-9]+', '_', 'g'), '_'), ''), 'reason_' || v_position);
    -- a built-in code typed in any case is that reason; a word typed twice is the reason it already is
    continue when exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id
                            and ((r.builtin and r.code = v_slug) or lower(r.name) = lower(v_word)));
    v_base := rtrim(left(v_slug, 36), '_');
    v_code := v_base;
    v_n := 1;
    while exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and r.code = v_code) loop
      v_n := v_n + 1;
      v_code := v_base || '_' || v_n;
    end loop;
    insert into public.counter_cash_reasons (workspace_id, code, builtin, name, processes, sort_order)
    values (p_workspace_id, v_code, false, v_word, array['paid_in', 'paid_out'], v_position);
    v_position := v_position + 10;
  end loop;
end;
$fn$;
revoke execute on function public.counter_cash_reasons_seed(uuid, text) from public, anon, authenticated;

-- Who configures the tills writes a reason: a new one of the business's own (null [p_code], its code made from its name),
-- or an existing one's name (its own only), processes, sort_order and archive. Answers the reason's code.
-- restates 0999: its live definition, with 1025's processes; a long name kept from the setting saves unchanged
create or replace function public.counter_cash_reason_save_v1(
  p_workspace_id uuid, p_code text, p_name text, p_processes text[], p_sort_order integer, p_archived boolean
) returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_row public.counter_cash_reasons;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
  v_code text;
  v_base text;
  v_n integer := 1;
begin
  perform public.command_actor(p_workspace_id, 'configureTill', 'counterCashReasons',
    'only who configures the tills sets the cash reasons', 'cash reasons are off in this business');
  if p_processes is null or cardinality(p_processes) = 0
     or not (p_processes <@ array['paid_in', 'paid_out', 'count_difference', 'price_override', 'stock_count_difference']) then
    perform public.refuse('DKL13', '{"reason": "reason_process"}'::jsonb, 'a reason serves at least one process');
  end if;
  if p_code is null then
    if v_name is null or char_length(v_name) > 60 then
      perform public.refuse('DKL13', '{"reason": "reason_name"}'::jsonb, 'a reason of the business has a name');
    end if;
    v_base := left(coalesce(nullif(btrim(regexp_replace(lower(v_name), '[^a-z0-9]+', '_', 'g'), '_'), ''), 'reason'), 36);
    v_code := v_base;
    while exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and r.code = v_code) loop
      v_n := v_n + 1;
      v_code := v_base || '_' || v_n;
    end loop;
    insert into public.counter_cash_reasons (workspace_id, code, builtin, name, processes, sort_order, archived)
    values (p_workspace_id, v_code, false, v_name, p_processes, coalesce(p_sort_order, 100), coalesce(p_archived, false))
    returning * into v_row;
  else
    select * into v_row from public.counter_cash_reasons
     where workspace_id = p_workspace_id and code = p_code for update;
    if v_row.id is null then
      perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'no such reason in this business');
    end if;
    -- a name kept whole from the old setting (up to 200 characters) stays as it is; a name typed now has up to 60
    if not v_row.builtin and (v_name is null or (char_length(v_name) > 60 and v_name is distinct from v_row.name)) then
      perform public.refuse('DKL13', '{"reason": "reason_name"}'::jsonb, 'a reason of the business has a name');
    end if;
    update public.counter_cash_reasons
       set name = case when builtin then null else v_name end,
           processes = (select array_agg(distinct p order by p) from unnest(p_processes) p),
           sort_order = coalesce(p_sort_order, sort_order),
           archived = coalesce(p_archived, archived)
     where id = v_row.id
     returning * into v_row;
  end if;
  return jsonb_build_object('code', v_row.code, 'builtin', v_row.builtin, 'name', v_row.name,
                            'processes', to_jsonb(v_row.processes), 'archived', v_row.archived, 'sort_order', v_row.sort_order);
end;
$fn$;
revoke execute on function public.counter_cash_reason_save_v1(uuid, text, text, text[], integer, boolean) from public, anon;
grant execute on function public.counter_cash_reason_save_v1(uuid, text, text, text[], integer, boolean) to authenticated;

select public.set_deskilo_schema_version(1056);
