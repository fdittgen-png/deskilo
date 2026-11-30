-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_guest_pass_offer(p_workspace_id uuid, p_id uuid, p_name text, p_unit text, p_price_cents integer, p_vat_rate_id uuid, p_active boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'guest passes are managed in the Deskilo app'; end if;
  if not public.feature_effective(p_workspace_id, 'guestPasses') then
    raise exception 'guest passes are off in this space';
  end if;
  if not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'not allowed to edit the guest passes' using errcode = '42501';
  end if;
  if p_vat_rate_id is not null and not exists (
    select 1 from public.vat_rates r where r.id = p_vat_rate_id and r.workspace_id = p_workspace_id) then
    raise exception 'unknown VAT rate';
  end if;
  if p_id is null then
    insert into public.guest_pass_offers (workspace_id, name, unit, price_cents, vat_rate_id, active)
    values (p_workspace_id, btrim(p_name), p_unit, p_price_cents, p_vat_rate_id, coalesce(p_active, true))
    returning id into v_id;
  else
    update public.guest_pass_offers
       set name = btrim(p_name), unit = p_unit, price_cents = p_price_cents,
           vat_rate_id = p_vat_rate_id, active = coalesce(p_active, true)
     where id = p_id and workspace_id = p_workspace_id
    returning id into v_id;
    if v_id is null then raise exception 'unknown guest pass'; end if;
  end if;
  return v_id;
end;
$function$
