-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_holding(p_workspace_id uuid, p_member_id uuid, p_product_id uuid, p_legacy jsonb, p_left integer, p_from date, p_until date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_p public.session_entitlement_products;
  v_id uuid;
begin
  -- a member already gone (deleted with their carnets) holds nothing more
  if not exists (select 1 from public.members m where m.id = p_member_id) then
    return null;
  end if;
  select * into v_p from public.session_entitlement_products where id = p_product_id;
  insert into public.session_entitlements as e
    (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, unit, legacy)
  values (p_workspace_id, p_member_id, v_p.id, public.session_entitlement_snapshot(v_p) || jsonb_build_object('unit', v_p.unit),
          case when v_p.kind = 'membership' then null else greatest(p_left, 0) end, p_from, p_until, 'active', 'migrated',
          v_p.unit, p_legacy)
  on conflict (workspace_id, (legacy ->> 'table'), (legacy ->> 'id')) where legacy is not null and state <> 'revoked' do update
    set sessions_left = excluded.sessions_left, valid_from = excluded.valid_from, valid_until = excluded.valid_until,
        revision = e.revision + 1
  returning e.id into v_id;
  return v_id;
end
$function$
