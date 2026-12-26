-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_invoice_pdf_template(p_workspace_id uuid, p_template jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'designDocuments') then
    raise exception 'not allowed to design the documents';
  end if;
  if p_template is null or jsonb_typeof(p_template) <> 'object' then raise exception 'template must be an object'; end if;
  if not jsonb_path_query_array(p_template - 'address_window', 'strict $.** ? (@.type() == "string" && @ != "")')
         <@ (select jsonb_path_query_array(coalesce(w.invoice_pdf_template, '{}'::jsonb), 'strict $.** ? (@.type() == "string" && @ != "")')
               from public.workspaces w where w.id = p_workspace_id) then
    perform public.require_feature(p_workspace_id, 'invoicePdfTemplate');
  end if;
  update public.workspaces set invoice_pdf_template = p_template where id = p_workspace_id;
end $function$
