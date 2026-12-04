-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_counter_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l record;
  v_p public.session_entitlement_products;
  v_units int;
  v_today date;
begin
  if not (old.state = 'draft' and new.state = 'finalized' and new.kind = 'sale')
     or not public.feature_effective(new.workspace_id, 'sessionPasses') then
    return null;
  end if;
  for l in select x.id, x.item_id, x.quantity from public.counter_receipt_lines x
            where x.workspace_id = new.workspace_id and x.receipt_id = new.id and x.item_id is not null order by x.line_no loop
    select * into v_p from public.session_entitlement_products p
     where p.workspace_id = new.workspace_id and p.catalogue_item_id = l.item_id and p.active;
    continue when v_p.id is null;
    if new.financial_subject_id is null then
      perform public.refuse('DKO07', '{"reason": "holder_required"}'::jsonb, 'a session product is sold to the person who will hold it');
    end if;
    if l.quantity <> trunc(l.quantity) or l.quantity < 1 then
      perform public.refuse('DKO07', '{"reason": "whole_units"}'::jsonb, 'a session product is sold whole');
    end if;
    v_units := l.quantity::int;
    v_today := coalesce(v_today, public.workspace_today(new.workspace_id));
    insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, source_line_id, source_unit)
    select new.workspace_id, new.financial_subject_id, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
           v_today + v_p.validity_days - 1, 'active', 'counter', l.id, u
      from generate_series(1, v_units) u
    on conflict (workspace_id, source_line_id, source_unit) where source_kind = 'counter' do nothing;
  end loop;
  return null;
end;
$function$
