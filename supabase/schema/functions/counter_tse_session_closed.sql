-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_session_closed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (old.state = 'open' and new.state = 'closed') then
    return new;
  end if;
  update public.counter_tse_transactions t set close_reason = 'session_closed'
    from public.counter_receipts r
   where r.workspace_id = new.workspace_id and r.till_session_id = new.id and r.state = 'draft'
     and t.workspace_id = r.workspace_id and t.receipt_id = r.id
     and t.state in ('requested', 'unknown') and t.close_reason is null;
  return new;
end;
$function$
