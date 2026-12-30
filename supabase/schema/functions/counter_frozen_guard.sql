-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_frozen_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_sys text[] := public.system_column_names();
  v_old jsonb;
  v_new jsonb;
begin
  -- only the cascade of a business's own deletion is let through: a DELETE run by the key's action while the business
  -- row is already gone. An update is refused at every depth, and a delete of a row of a business that still exists is
  -- an edit. (Deleting a business deletes what is its own; what must be kept for a retention period is the operator's
  -- decision before the deletion, as for the other records of the business.)
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'counter_receipts' then
    if tg_op = 'DELETE' then
      if old.state in ('finalized', 'ended') then
        raise exception 'a finalized receipt is never deleted' using errcode = 'DKL03';
      end if;
      return old;
    end if;
    if old.state in ('finalized', 'ended') then
      raise exception 'a finalized receipt is never edited: a correction is a new receipt' using errcode = 'DKL03';
    end if;
    return new;
  elsif tg_table_name = 'counter_receipt_lines' then
    -- the receipt the line belongs to and, on an update, the one it would join: neither is finalized
    if exists (select 1 from public.counter_receipts r
                where r.state in ('finalized', 'ended')
                  and (r.id = old.receipt_id or (tg_op = 'UPDATE' and r.id = new.receipt_id))) then
      raise exception 'the lines of a finalized receipt are never edited' using errcode = 'DKL03';
    end if;
    return coalesce(new, old);
  else
    if tg_op = 'DELETE' then
      raise exception 'a tender is never deleted' using errcode = 'DKL03';
    end if;
    -- given back once, as a whole (when, by whom, with which reference), and only a card payment that was accepted before
    if (new.given_back_at, new.given_back_by_member_id, new.given_back_ref)
         is distinct from (old.given_back_at, old.given_back_by_member_id, old.given_back_ref)
       and (old.given_back_at is not null or old.kind <> 'card' or old.state <> 'accepted' or new.state <> 'accepted'
            or num_nulls(new.given_back_at, new.given_back_by_member_id, new.given_back_ref) > 0) then
      raise exception 'a card payment given back is recorded once, as a whole, after it was accepted' using errcode = 'DKL03';
    end if;
    v_old := to_jsonb(old) - v_sys - array['state', 'provider_ref', 'reconciliation', 'resolved_at', 'resolved_by_member_id', 'authorized_minor', 'given_back_at', 'given_back_by_member_id', 'given_back_ref'];
    v_new := to_jsonb(new) - v_sys - array['state', 'provider_ref', 'reconciliation', 'resolved_at', 'resolved_by_member_id', 'authorized_minor', 'given_back_at', 'given_back_by_member_id', 'given_back_ref'];
    if v_old is distinct from v_new then
      raise exception 'what a tender is for and how much is never edited' using errcode = 'DKL03';
    end if;
    return new;
  end if;
end;
$function$
