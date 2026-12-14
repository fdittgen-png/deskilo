-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one anchored patch of apply_stock_on_confirm; no row changes)
--
-- #4904 -- a product a member consumes and is billed for on their monthly bill (a confirmed service_charge on a stockable
-- item) already leaves the stock, traced to its event and refused as the till refuses (stock.allow_negative). It always
-- left MAIN, while an invoice's goods leave the place the business sells from (stock.invoice_sale_place, MAIN unless
-- chosen). The member's bill is invoiced like any other, so its goods now leave that same place, with the places inside
-- it; a place that is not one to sell from refuses the confirmation as an invoice is refused (DKI01 stock_sale_place).
-- Decision recorded on #4904: no setting of its own, the invoice's place is the bill's.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.apply_stock_on_confirm()'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    E'      v_main := public.stock_place(new.workspace_id, ''warehouse'');',
    E'      -- #4904: from the place the business sells from, as an invoice (MAIN unless chosen)\n      select p.place_id into v_main from public.invoice_sale_place(new.workspace_id) p;\n      if v_main is null then\n        raise exception ''invoice_essentials_missing'' using errcode = ''DKI01'', detail = ''stock_sale_place'';\n      end if;');
  if v_new is null then
    raise exception '1184: apply_stock_on_confirm sale place anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1184);
