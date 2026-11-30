-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_receipt_of_till(p_workspace_id uuid, p_till_id uuid, p_receipt_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_till_id is null or not exists (
       select 1 from public.counter_receipts r
         join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
        where r.id = p_receipt_id and r.workspace_id = p_workspace_id and s.till_id = p_till_id) then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
end;
$function$
