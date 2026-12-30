-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustment_waits(p_record payment_adjustments)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case p_record.kind when 'fee' then p_record.state = 'done' else public.payment_adjustment_holds(p_record.state) end
     and not exists (
       select 1 from public.payment_adjustment_answers s
        where s.adjustment_id = p_record.id
          and s.position = (select max(n.position) from public.payment_adjustment_answers n where n.adjustment_id = p_record.id)
          and s.turns = p_record.turns and s.owes is distinct from 'undecided' and (s.what <> 'refund' or s.refund_id is not null));
$function$
