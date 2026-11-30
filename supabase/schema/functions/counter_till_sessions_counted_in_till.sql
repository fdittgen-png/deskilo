-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_sessions_counted_in_till()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_till public.counter_tills;
  v_bad bigint;
begin
  select * into v_till from public.counter_tills where id = new.till_id;
  v_bad := coalesce(
    public.counter_count_refusal(v_till, new.float_denominations, case when tg_op = 'UPDATE' then old.float_denominations end),
    public.counter_count_refusal(v_till, new.counted_denominations, case when tg_op = 'UPDATE' then old.counted_denominations end));
  if v_bad is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'denomination', 'value', v_bad),
      'a value this till has no note or coin of');
  end if;
  return new;
end;
$function$
