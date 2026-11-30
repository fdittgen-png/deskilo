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
  update public.workspaces set invoice_pdf_template = p_template where id = p_workspace_id;
end $function$
