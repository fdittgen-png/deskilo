CREATE OR REPLACE FUNCTION public.counter_till_sessions_difference_reason()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.difference_reason is not null and btrim(new.difference_reason) <> ''
     and new.difference_reason is distinct from (case when tg_op = 'UPDATE' then old.difference_reason end)
     and not public.counter_cash_reason_active(new.workspace_id, new.difference_reason, 'count_difference') then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
  end if;
  return new;
end;
$function$
