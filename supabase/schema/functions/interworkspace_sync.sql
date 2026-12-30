-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_sync(p_order interworkspace_orders, OUT state text, OUT reason text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_side text;
  s record;
  b record;
begin
  state := 'in_sync';
  reason := '';
  if p_order.state <> 'linked' then return; end if;
  if public.interworkspace_stands(p_order) then
    select c.side into v_side from public.interworkspace_changes c where c.order_id = p_order.id and c.state = 'pending' order by public.interworkspace_change_moment(c, p_order), c.side limit 1;
    if v_side is not null then
      state := case v_side when 'seller' then 'pending_buyer' else 'pending_seller' end;
      return;
    end if;
  end if;
  select * into s from public.interworkspace_firm(p_order, 'seller');
  select * into b from public.interworkspace_firm(p_order, 'buyer');
  if s.state = 'none' or b.state = 'none' then return; end if;
  if s.state = 'cancelled' or b.state = 'cancelled' then
    if s.state <> b.state then state := 'diverged'; reason := 'cancelled'; end if;
  elsif s.state = 'unstated' then
    state := 'diverged';
    reason := 'price';
  elsif s.state <> 'draft' and s.terms ->> 'currency' is distinct from b.terms ->> 'currency' then
    state := 'diverged';
    reason := 'currency';
  elsif s.state <> 'draft' and not public.interworkspace_agree(p_order, s.terms, b.terms) then
    state := 'diverged';
    reason := 'terms';
  end if;
end;
$function$
