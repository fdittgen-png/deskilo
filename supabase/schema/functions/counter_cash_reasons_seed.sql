-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_reasons_seed(p_workspace_id uuid, p_words text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
