-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_answers_check(p_workspace_id uuid, p_invoice_id uuid, p_goods jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- a credit note is answered in words of its own, so that an approval that waits says which question it answers
  v_note boolean := exists (select 1 from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.credit_of_invoice_id is not null);
begin
  if p_goods is null then return; end if;
  if jsonb_typeof(p_goods) <> 'array'
     or exists (select 1 from jsonb_array_elements(p_goods) g
                 where jsonb_typeof(g) <> 'object' or coalesce(g ->> 'goods', '') <> all (case when v_note then array['here', 'gone'] else array['back', 'out'] end) or g ->> 'line_id' is null)
     or (select count(*) <> count(distinct g ->> 'line_id') from jsonb_array_elements(p_goods) g)
     or exists (select 1 from (select x.line_id from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) x where not v_note
                               union all select x.line_id from public.credit_note_goods_lines(p_workspace_id, p_invoice_id) x where v_note) o
                 where not exists (select 1 from jsonb_array_elements(p_goods) g where g ->> 'line_id' = o.line_id)) then
    raise exception 'say for each line whether its goods are back' using errcode = 'DKI04', detail = '{"reason": "goods_unanswered"}';
  end if;
end;
$function$
