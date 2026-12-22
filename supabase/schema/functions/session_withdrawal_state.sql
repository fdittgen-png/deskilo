-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_withdrawal_state(p_notice uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select case s.step when 'credited' then 'refund_open' when 'credit_open' then 'credit_open' when 'declined' then 'declined'
                       when 'accepted' then 'credit_open' else 'settled' end
      from public.session_withdrawal_steps s where s.notice_id = p_notice order by s.ord desc limit 1), 'to_decide')
$function$
