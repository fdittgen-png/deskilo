-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_list_cursor(p_after jsonb, p_sort text, p_descending boolean, p_by_text boolean, OUT after_number numeric, OUT after_text text, OUT after_blank boolean, OUT after_created timestamp with time zone, OUT after_id uuid)
 RETURNS record
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_value jsonb := p_after -> 'value';
begin
  -- a page goes on only in the order it was begun in
  if p_after -> 'version' is distinct from '1'::jsonb or p_after ->> 'sort' is distinct from p_sort
     or p_after -> 'descending' is distinct from to_jsonb(p_descending) then
    raise exception 'the page to continue from is not one this list gave' using errcode = 'DKQ06', detail = 'after';
  end if;
  begin
    after_created := (p_after ->> 'created')::timestamptz;
    after_id := (p_after ->> 'id')::uuid;
    after_blank := v_value = 'null'::jsonb;
    if jsonb_typeof(v_value) = 'number' and not p_by_text then after_number := (v_value #>> '{}')::numeric; end if;
    if jsonb_typeof(v_value) = 'string' and p_by_text then after_text := v_value #>> '{}'; end if;
  exception when data_exception then
    after_id := null;
  end;
  if after_id is null or after_created is null or after_blank is null or (not after_blank and after_number is null and after_text is null) then
    raise exception 'the page to continue from is not one this list gave' using errcode = 'DKQ06', detail = 'after';
  end if;
end;
$function$
