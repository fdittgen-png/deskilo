-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_number_at_send()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.document_number is not null and new.document_number is distinct from old.document_number then
    perform public.refuse('DKX11', '{"problem": "document_number"}'::jsonb, 'a purchase order keeps the number it was sent with');
  end if;
  if old.state = 'draft' and new.state in ('sent', 'partly_received', 'received') and new.document_number is null then
    new.document_number := public.next_document_number(new.workspace_id, 'purchase_order');
  end if;
  return new;
end;
$function$
