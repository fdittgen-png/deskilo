CREATE OR REPLACE FUNCTION public.may_view_invoice(p_invoice_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.invoices i
     where i.id = p_invoice_id
       and public.may_view_member_finances(i.member_id)
  );
$function$
