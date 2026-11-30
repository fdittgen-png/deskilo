CREATE OR REPLACE FUNCTION public.invoice_legal_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.legal_snapshot is null then
    new.legal_snapshot := public.invoice_legal_snapshot(
      new.workspace_id, new.member_id, new.parties);
  end if;
  return new;
end;
$function$
