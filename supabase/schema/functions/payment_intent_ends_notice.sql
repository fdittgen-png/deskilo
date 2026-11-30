CREATE OR REPLACE FUNCTION public.payment_intent_ends_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  begin
    perform public.payment_attempt_notice_end(new.id,
      case when new.status = 'captured' then 'settled' else 'ended' end);
  exception when others then
    if left(sqlstate, 2) in ('40', '53') or sqlstate = '55P03' then
      raise;
    end if;
    raise warning 'the notice of payment attempt % was not ended (%)', new.id, sqlstate;
  end;
  return new;
end;
$function$
