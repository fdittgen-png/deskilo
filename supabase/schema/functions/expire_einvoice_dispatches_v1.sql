CREATE OR REPLACE FUNCTION public.expire_einvoice_dispatches_v1(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_n integer;
begin
  update public.invoice_transmissions set phase = 'uncertain'
    where workspace_id = p_workspace_id and phase = 'sent'
      and deadline is not null and deadline < now();
  get diagnostics v_n = row_count;
  return v_n;
end;
$function$
