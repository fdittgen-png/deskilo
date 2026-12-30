-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reversal_mark_follows(p_intent_id uuid, p_said boolean)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.payment_intents i
     set reversal_reviewed_at = case when not w.waits then now() end -- real time: when a person pressed the button
    from (select exists (select 1 from public.payment_adjustments a where a.intent_id = p_intent_id and a.kind <> 'fee'
                            and public.payment_adjustment_waits(a)) as waits) w
   where i.id = p_intent_id and i.status = 'reversed'
     and ((w.waits and i.reversal_reviewed_at is not null) or (p_said and not w.waits and i.reversal_reviewed_at is null));
$function$
