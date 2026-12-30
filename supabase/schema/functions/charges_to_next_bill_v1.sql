-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charges_to_next_bill_v1(p_workspace_id uuid, p_request_id uuid, p_charge_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_done jsonb;
  c record;
  le public.ledger_entries;
  v_facts jsonb;
  v_back uuid;
  v_new uuid;
  v_moved integer := 0;
begin
  perform public.mcp_require_native();
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues bills puts a charge onto the next one' using errcode = 'DKN01';
  end if;
  if coalesce(cardinality(p_charge_ids), 0) not between 1 and 1000 then
    raise exception 'name the charges to move' using errcode = 'DKN02';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'charges_to_next_bill',
    md5(jsonb_build_array(auth.uid(), p_charge_ids)::text));
  if v_done is not null then return v_done; end if;
  -- no bill is made, and nobody else moves a charge, while this one looks
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  for c in select x.* from public.charges_without_bill(p_workspace_id) x
            where x.charge_id = any (p_charge_ids) and x.state in ('ready', 'check') order by x.day, x.charge_id loop
    select * into le from public.ledger_entries where id = c.charge_id;
    v_facts := coalesce(le.text_facts, public.charge_day_facts(le.description, c.day));
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent, text_facts)
    values (le.workspace_id, le.member_id, 'credit', 'adjustment', le.amount_cents, 'Cancelled: ' || le.description, le.period, c.day, le.vat_percent,
            jsonb_build_object('kind', 'cancelled', 'version', 1, 'values', jsonb_build_object('of', v_facts)))
    returning id into v_back;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, occurred_on, vat_percent, text_facts)
    values (le.workspace_id, le.member_id, 'charge', le.category, le.amount_cents, le.description, c.to_period, le.event_id, c.day,
            -- an entry without a rate would take the one of the new month
            coalesce(le.vat_percent, public.workspace_default_vat_percent(p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, le.period))),
            v_facts)
    returning id into v_new;
    insert into public.ledger_charge_moves
      (workspace_id, member_id, charge_id, reversal_ledger_id, to_charge_id, from_period, to_period, actor_member_id, moved_at)
    values (p_workspace_id, le.member_id, le.id, v_back, v_new, le.period, c.to_period, v_me, public.business_now(p_workspace_id));
    -- and the request it came from says the month that bills it
    update public.events set payload = payload || jsonb_build_object('period', c.to_period, 'wanted_period', le.period, 'day', c.day)
     where id = le.event_id and type = 'service_charge';
    -- the booking of a room names the entry that is billed
    update public.reservation_charges set ledger_charge_id = v_new, period = c.to_period where ledger_charge_id = le.id;
    v_moved := v_moved + 1;
  end loop;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('moved', v_moved, 'stayed', (select count(distinct x) from unnest(p_charge_ids) x) - v_moved));
end
$function$
