-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4366 (CS4) -- what a till offers of the receipt once a sale is made, set per till by who manages the tills:
--   * counter_tills.receipt_offer  'print' (the receipt prints by itself), 'share' (it opens to be shared), 'none'
--                                  (nothing by itself; the cashier still prints or shows it on demand); null is the
--                                  device's own printer setting.
--   * counter_till_receipt_offer_set_v1(workspace, till, offer)  sets it (null clears it); refused DKL02 for a till of
--                                  another business or an unknown offer.

-- audience: all row readers
alter table public.counter_tills add column receipt_offer text
  check (receipt_offer is null or receipt_offer in ('print', 'share', 'none'));

-- Who manages the tills sets what a till offers of the receipt; null is the device's printer setting. Answers the offer.
create or replace function public.counter_till_receipt_offer_set_v1(p_workspace_id uuid, p_till_id uuid, p_offer text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'manageSites', 'counterTillSessions',
    'only who manages the sites sets up a till', 'till sessions are off in this business');
  select * into v_till from public.counter_tills where id = p_till_id and workspace_id = p_workspace_id for update;
  if v_till.id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'no such till in this business');
  end if;
  if p_offer is not null and p_offer not in ('print', 'share', 'none') then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'receipt_offer', 'value', p_offer), 'a till offers the receipt printed, shared or not at all');
  end if;
  update public.counter_tills set receipt_offer = p_offer where id = p_till_id returning * into v_till;
  return jsonb_build_object('till_id', v_till.id, 'receipt_offer', v_till.receipt_offer);
end;
$fn$;
revoke execute on function public.counter_till_receipt_offer_set_v1(uuid, uuid, text) from public, anon;
grant execute on function public.counter_till_receipt_offer_set_v1(uuid, uuid, text) to authenticated;

select public.set_deskilo_schema_version(1054);
