-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.confirm_tax_reference(p_id uuid, p_source text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.tax_reference;
  v_extra text := btrim(coalesce(p_source, ''));
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_platform_owner() then
    raise exception 'platform owners only' using errcode = 'DKN01';
  end if;
  select * into v_row from public.tax_reference where id = p_id;
  if not found then raise exception 'unknown version'; end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'tax_reference:' || v_row.domain || ':' || v_row.country || ':' || v_row.key, 0));
  select * into v_row from public.tax_reference where id = p_id for update;
  if not found then raise exception 'unknown version'; end if;
  if v_row.confirmed then raise exception 'the version is already confirmed'; end if;

  update public.tax_reference
     set confirmed = true,
         source = case when v_extra = '' then source else source || ' | confirmed: ' || v_extra end
   where id = p_id
  returning * into v_row;

  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'tax_reference_confirm', 'platform_owner:' || auth.uid(),
          jsonb_build_object('id', v_row.id, 'domain', v_row.domain, 'country', v_row.country,
                             'key', v_row.key, 'valid_from', v_row.valid_from,
                             'source', v_row.source));

  return jsonb_build_object('id', v_row.id, 'domain', v_row.domain, 'country', v_row.country,
                            'key', v_row.key, 'valid_from', v_row.valid_from, 'valid_to', v_row.valid_to,
                            'value', v_row.value, 'source', v_row.source, 'confirmed', v_row.confirmed);
end;
$function$
