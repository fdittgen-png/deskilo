-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_set_till_item_v1(p_workspace_id uuid, p_product_id uuid, p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_p public.session_entitlement_products;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKO16', '{"reason": "not_allowed"}'::jsonb, 'only someone who manages billing names a till key');
  end if;
  if not public.use_catalogue_on(p_workspace_id) then
    perform public.refuse('DKN01', '{"feature": "useCatalogue"}'::jsonb, 'the catalogue is off in this workspace');
  end if;
  select * into v_p from public.session_entitlement_products p
   where p.workspace_id = p_workspace_id and p.id = p_product_id for update;
  if v_p.id is null then
    perform public.refuse('DKO16', '{"reason": "unknown"}'::jsonb, 'no such pass');
  end if;
  if coalesce(v_p.legacy ->> 'table', '') not in ('credit_products', 'packages') then
    perform public.refuse('DKO16', '{"reason": "not_a_pass"}'::jsonb, 'only a carnet or a day package is named a till key here');
  end if;
  if p_item_id is not null and exists (
       select 1 from public.session_entitlement_products p
        where p.workspace_id = p_workspace_id and p.catalogue_item_id = p_item_id and p.id <> v_p.id) then
    perform public.refuse('DKO16', '{"reason": "item_taken"}'::jsonb, 'that till item already sells another pass');
  end if;
  update public.session_entitlement_products set catalogue_item_id = p_item_id, revision = revision + 1 where id = v_p.id;
  return jsonb_build_object('id', v_p.id, 'catalogue_item_id', p_item_id);
end
$function$
