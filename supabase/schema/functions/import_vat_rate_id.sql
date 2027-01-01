-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_vat_rate_id(p_workspace_id uuid, p_label text, p_held uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_active boolean;
begin
  if nullif(btrim(coalesce(p_label, '')), '') is null then
    return null;
  end if;
  select r.id, r.active into v_id, v_active from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.label = p_label
   order by r.active desc, r.id is not distinct from p_held desc, r.created_at limit 1;
  if v_id is null or (not v_active and v_id is distinct from p_held) then
    perform public.refuse('DKG11', jsonb_build_object('field', 'vat_rate', 'reason', 'vat_rate_unknown', 'label', p_label),
      format('the VAT rate %s is not an active rate of this business', p_label));
  end if;
  return v_id;
end;
$function$
