CREATE OR REPLACE FUNCTION public.invoice_original_may_upload(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null
     and not public.mcp_is_delegated()
     and exists (select 1 from public.invoices i
                  where i.id = public.invoice_original_invoice(p_name)
                    and i.workspace_id::text = split_part(p_name, '/', 1)
                    and i.keeps_original
                    and public.has_permission(i.workspace_id, 'issueInvoices'))
     and not exists (select 1 from public.invoice_originals o
                      where o.invoice_id = public.invoice_original_invoice(p_name));
$function$
