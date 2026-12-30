-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_withdrawn(l remote_business_links, p_ref uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.remote_orders;
begin
  select * into r from public.remote_orders o where o.workspace_id = l.workspace_id and o.link_id = l.link_id and o.order_ref = p_ref for update;
  if r.id is null then
    -- remembered, so that the order itself makes no draft when it comes later
    insert into public.remote_orders (workspace_id, link_id, order_ref, generation, side, state) values (l.workspace_id, l.link_id, p_ref, l.generation, 'seller', 'withdrawn');
  elsif r.state = 'open' then
    update public.remote_orders set state = 'withdrawn', acted_by = null, acted_at = public.business_now(l.workspace_id) where id = r.id;
    perform public.remote_order_draft_goes(r.id);
  elsif r.state in ('confirmed', 'declined') then
    return jsonb_build_object('outcome', r.state || '_already', 'answer', case r.state when 'confirmed' then public.remote_order_confirmation(r)
      else jsonb_build_object('fingerprint', r.fingerprint, 'reason', r.answer ->> 'reason') end);
  elsif r.state = 'check' then
    return '{"outcome": "order_differs"}';
  end if;
  return '{"outcome": "applied"}';
end;
$function$
