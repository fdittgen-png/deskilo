CREATE OR REPLACE FUNCTION public.invoice_issuing_site_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- A site the server names for the invoice, of this business, stays; a
  -- credit note follows the invoice it replaces.
  new.site_id := coalesce(
    (select s.id from public.sites s
      where s.id = new.site_id and s.workspace_id = new.workspace_id),
    (select o.site_id from public.invoices o
      where o.id = new.replaces_invoice_id and o.workspace_id = new.workspace_id),
    public.invoice_issuing_site(new.workspace_id, new.parties));
  return new;
end;
$function$
