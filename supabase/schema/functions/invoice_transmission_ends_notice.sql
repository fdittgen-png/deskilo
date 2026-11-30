CREATE OR REPLACE FUNCTION public.invoice_transmission_ends_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  begin
    perform public.einvoice_unknown_notice_end(new.id, new.phase);
  exception when others then
    if left(sqlstate, 2) in ('40', '53') or sqlstate = '55P03' then
      raise;
    end if;
    raise warning 'the notice of e-invoice transmission % was not ended (%)', new.id, sqlstate;
  end;
  return new;
end;
$function$
