-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_tax_reference(p_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.tax_reference;
  v_prev public.tax_reference;
  v_next date;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_platform_owner() then
    raise exception 'platform owners only' using errcode = 'DKN01';
  end if;
  if p_reason is null or btrim(p_reason) = '' then
    raise exception 'a reason is required';
  end if;
  select * into v_row from public.tax_reference where id = p_id;
  if not found then raise exception 'unknown version'; end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'tax_reference:' || v_row.domain || ':' || v_row.country || ':' || v_row.key, 0));
  select * into v_row from public.tax_reference where id = p_id for update;
  if not found then raise exception 'unknown version'; end if;
  if v_row.confirmed then
    raise exception 'a confirmed version is history and is only superseded';
  end if;
  if v_row.valid_from <= current_date then
    raise exception 'a version already in force is history and is only superseded';
  end if;

  delete from public.tax_reference where id = p_id;

  -- The predecessor was closed on this version's first day: it runs on
  -- until the next later version, or stays open.
  select * into v_prev from public.tax_reference t
   where t.domain = v_row.domain and t.country = v_row.country and t.key = v_row.key
     and t.valid_from < v_row.valid_from
   order by t.valid_from desc limit 1;
  if found and v_prev.valid_to = v_row.valid_from then
    select min(t.valid_from) into v_next from public.tax_reference t
     where t.domain = v_row.domain and t.country = v_row.country and t.key = v_row.key
       and t.valid_from > v_row.valid_from;
    update public.tax_reference set valid_to = v_next where id = v_prev.id;
  end if;

  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'tax_reference_withdraw', 'platform_owner:' || auth.uid(),
          jsonb_build_object('reason', btrim(p_reason), 'version', to_jsonb(v_row)));

  return jsonb_build_object('id', v_row.id, 'domain', v_row.domain, 'country', v_row.country,
                            'key', v_row.key, 'valid_from', v_row.valid_from);
end;
$function$
