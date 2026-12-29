-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_reopen(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform set_config('deskilo.remote_order', p_id::text, true);
  update public.purchase_orders p set state = 'draft', sent_at = null, sent_via = null, revision = p.revision + 1
    from public.remote_orders o where o.id = p_id and p.id = o.purchase_order_id and p.state = 'sent'
     and not exists (select 1 from public.purchase_documents d where d.purchase_order_id = p.id);
  perform set_config('deskilo.remote_order', '', true);
end;
$function$
