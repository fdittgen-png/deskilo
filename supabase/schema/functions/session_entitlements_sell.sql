-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_sell(p_sale counter_receipts)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l record;
  v_p public.session_entitlement_products;
  v_units int;
  v_today date;
  v_passes boolean;
  v_catalogue boolean;
  v_paid boolean;
begin
  v_passes := public.feature_effective(p_sale.workspace_id, 'sessionPasses');
  v_catalogue := public.use_catalogue_on(p_sale.workspace_id);
  if not (v_passes or v_catalogue) then
    return;
  end if;
  v_paid := exists (select 1 from public.counter_tenders t where t.workspace_id = p_sale.workspace_id and t.receipt_id = p_sale.id
                       and t.kind = 'card' and t.state = 'accepted');
  for l in select x.id, x.item_id, x.quantity from public.counter_receipt_lines x
            where x.workspace_id = p_sale.workspace_id and x.receipt_id = p_sale.id and x.item_id is not null order by x.line_no loop
    select * into v_p from public.session_entitlement_products p
     where p.workspace_id = p_sale.workspace_id and p.catalogue_item_id = l.item_id and (p.active or v_paid)
     order by p.active desc, p.created_datetime desc limit 1;
    continue when v_p.id is null;
    continue when (v_p.legacy is null and not v_passes) or (v_p.legacy is not null and not v_catalogue);
    if p_sale.financial_subject_id is null then
      perform public.refuse('DKO07', '{"reason": "holder_required"}'::jsonb, 'a session product is sold to the person who will hold it');
    end if;
    if l.quantity <> trunc(l.quantity) or l.quantity < 1 then
      perform public.refuse('DKO07', '{"reason": "whole_units"}'::jsonb, 'a session product is sold whole');
    end if;
    v_units := l.quantity::int;
    if v_p.legacy is not null then
      perform public.use_catalogue_counter_sell(v_p, p_sale.financial_subject_id, l.id, v_units);
      continue;
    end if;
    v_today := coalesce(v_today, public.workspace_today(p_sale.workspace_id));
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, source_line_id, source_unit, unit)
    select p_sale.workspace_id, p_sale.financial_subject_id, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
           public.use_catalogue_valid_until(v_p, v_today), 'active', 'counter', l.id, u, v_p.unit
      from generate_series(1, v_units) u
    on conflict (workspace_id, source_line_id, source_unit) where source_kind = 'counter' do nothing;
  end loop;
end;
$function$
