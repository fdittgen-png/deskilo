-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one nullable column on session_entitlements; the kind of source widened; one index on the products; two triggers on the
--  counter; no row changes)
--
-- #3633 (v3, studio S4.B2) -- what pays for a session, sold at the counter: a counter receipt line of a service that a
-- session product names as its catalogue mapping holds that product for the receipt's customer.
--   * Once per sold unit: a line of two passes holds two; finalized, each is active at once (a counter sale is paid when it
--     is final: a declined or unknown card leaves it a draft, which holds nothing); a finalize asked again holds nothing
--     more. Each entitlement keeps the receipt line and its unit.
--   * A session product sold at the counter needs the person who will hold it: a sale of one to nobody is refused, as is a
--     part of a pass.
--   * A correction of the line revokes what it takes back, the unused first, whether or not the session passes are on: a
--     revoked entitlement pays for nothing more, and the sessions already delivered keep their uses.
--   * The entitlements' rule refuses a member's own write while the feature is off, never the server's commands and
--     triggers (which check the feature themselves where it matters): a correction made with the passes off still revokes.
--   * One active product per catalogue service: the counter never guesses between two.
-- Only while the feature is on: with it off, the counter sells the service as it always has.
-- Refusals: DKO07 a sale at the counter refused (the detail names why).

-- ── where a counter sale's entitlement came from ─────────────────────────────────────────────────────
-- audience: all row readers (as readable as the entitlement they belong to)
alter table public.session_entitlements add column if not exists source_unit int check (source_unit between 1 and 1000);
alter table public.session_entitlements
  drop constraint session_entitlements_source_kind_check,
  add constraint session_entitlements_source_kind_check check (source_kind in ('sale', 'grant', 'counter')),
  add constraint session_entitlements_counter check ((source_kind = 'counter') = (source_unit is not null and source_line_id is not null));
create unique index session_entitlements_one_per_counter_unit on public.session_entitlements (workspace_id, source_line_id, source_unit)
  where source_kind = 'counter';
create unique index session_entitlement_products_one_per_service on public.session_entitlement_products (workspace_id, catalogue_item_id)
  where active and catalogue_item_id is not null;

-- ── the rule of a session entitlement row: a member's own write waits for the feature, the server's does not ──
-- restates 1073
create or replace function public.session_entitlement_rules()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'UPDATE' and new.workspace_id <> old.workspace_id then
    perform public.refuse('DKO03', '{"reason": "business_fixed"}'::jsonb, 'a session entitlement row stays with its business');
  end if;
  -- a member writing the table directly (its row policies) while the feature is off; a server command or trigger runs as
  -- its owner, never as `authenticated`, and is not refused here
  if current_user = 'authenticated' and auth.uid() is not null
     and not public.feature_effective(case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$fn$;
revoke execute on function public.session_entitlement_rules() from public, anon, authenticated;

-- ── finalized: what the lines hold ───────────────────────────────────────────────────────────────────
create or replace function public.session_entitlements_on_counter_sale()
returns trigger language plpgsql security definer set search_path = public as $fn$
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
$fn$;
revoke execute on function public.session_entitlements_on_counter_sale() from public, anon, authenticated;
create trigger session_entitlements_on_counter_sale after update of state on public.counter_receipts
  for each row execute function public.session_entitlements_on_counter_sale();

-- ── corrected: what is taken back is revoked, the unused first ───────────────────────────────────────
create or replace function public.session_entitlements_on_counter_correction()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_units int;
begin
  -- whether or not the session passes are on: a corrected sale never leaves its passes to be used again
  if new.corrects_line_id is null then
    return null;
  end if;
  v_units := floor(new.quantity)::int;
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.id in (
     select x.id from public.session_entitlements x
      where x.workspace_id = new.workspace_id and x.source_kind = 'counter' and x.source_line_id = new.corrects_line_id
        and x.state <> 'revoked'
      order by (select count(*) from public.session_entitlement_uses u where u.entitlement_id = x.id and u.state = 'used'),
               x.source_unit desc
      limit v_units);
  return null;
end;
$fn$;
revoke execute on function public.session_entitlements_on_counter_correction() from public, anon, authenticated;
create trigger session_entitlements_on_counter_correction after insert on public.counter_receipt_lines
  for each row execute function public.session_entitlements_on_counter_correction();

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1077);
