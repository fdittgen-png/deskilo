-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_answers_check(p_workspace_id uuid, p_invoice_id uuid, p_goods jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_goods is null then return; end if;
  if jsonb_typeof(p_goods) <> 'array'
     or exists (select 1 from jsonb_array_elements(p_goods) g
                 where jsonb_typeof(g) <> 'object' or coalesce(g ->> 'goods', '') not in ('back', 'out') or g ->> 'line_id' is null)
     or (select count(*) <> count(distinct g ->> 'line_id') from jsonb_array_elements(p_goods) g)
     or exists (select 1 from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) o
                 where not exists (select 1 from jsonb_array_elements(p_goods) g where g ->> 'line_id' = o.line_id)) then
    raise exception 'say for each line whether its goods are back' using errcode = 'DKI04', detail = '{"reason": "goods_unanswered"}';
  end if;
end;
$function$
