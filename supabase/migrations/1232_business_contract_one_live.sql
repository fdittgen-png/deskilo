-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more refusal of an existing command; an app of the last release reads DKX14 as an unknown refusal and saves
--  nothing, as it does for every other refusal of the command)
--
-- A supplier has one live contract per amount and rhythm. The offer "this comes back every month" on an approved bill
-- recorded from a debit hides itself when it reads such a contract among the schedules, but a person who holds managePurchases
-- without viewFinances or approveExpenses reads only the schedules they made, so the offer stays open beside a
-- contract someone else made. The server keeps the rule for every door:
--
--   * `save_business_contract_v1` refuses a second live (pending or active) contract of the same supplier, amount and
--     rhythm (unit and every) with DKX14, whatever its title and dates. A lease or a rented room of that supplier,
--     amount and rhythm counts too: its occurrences already expect that bill. The check runs after the request id is
--     read, so a request already answered still replays its contract, and under a lock on the supplier, so two saves
--     at the same moment cannot both pass it. The refusal names no schedule: the person learns that the contract
--     exists, nothing of it.
--
-- Anchored patch of the insert only (1215 created the function whole): a restatement would carry the whole body for
-- seven new lines and drop any later patch without a word.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $migration$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_business_contract_v1(uuid, jsonb, uuid)'::regprocedure),
    $o$  if v_done is not null then return v_done; end if;
$o$,
    -- The check goes right after the replay: a request already answered must answer its own contract, which the
    -- check would otherwise find and refuse. The lock serialises two saves of the same supplier, else both would
    -- read no contract and both insert. contract_id, not origin, says "a contract": a lease or a rented room of the
    -- supplier already expects that bill, as the offer in the app reads it.
    $n$  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtextextended('business_contract:' || p_workspace_id::text || v_supplier::text, 0));
  if exists (select 1 from public.expense_schedules es
              where es.workspace_id = p_workspace_id and es.supplier_id = v_supplier and es.contract_id is not null
                and es.amount_cents = v_amount and es.unit = v_unit and es.every = v_every
                and es.status in ('pending', 'active')) then
    raise exception 'this supplier already has a live contract of this amount and rhythm' using errcode = 'DKX14';
  end if;
$n$);
  if v_def is null then raise exception '1232: save_business_contract_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$migration$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1232);
