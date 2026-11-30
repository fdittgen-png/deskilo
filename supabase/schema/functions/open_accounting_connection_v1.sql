-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_accounting_connection_v1(p_workspace_id uuid, p_issuer_site_id uuid, p_target_id text, p_auth_kind text, p_display_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.accounting_connector_actor(p_workspace_id, 'manageBilling');
  v_ways jsonb := public.accounting_connection_targets() -> btrim(coalesce(p_target_id, ''));
  c public.accounting_connections;
begin
  if v_ways is null or btrim(coalesce(p_target_id, '')) = 'hmrc_mtd' then
    raise exception 'unknown accounting target: %', btrim(coalesce(p_target_id, '')) using errcode = '22023';
  end if;
  if not v_ways ? coalesce(p_auth_kind, '') then
    raise exception 'this target is not connected by %', coalesce(p_auth_kind, '') using errcode = '22023';
  end if;
  if not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this space' using errcode = 'DKA03';
  end if;
  if exists (select 1 from public.accounting_connections x
              where x.issuer_site_id = p_issuer_site_id and x.target_id = btrim(p_target_id)
                and x.revoked_at is null) then
    raise exception 'this issuer is already connected to this target: revoke it first' using errcode = 'DKA01';
  end if;
  insert into public.accounting_connections
    (workspace_id, issuer_site_id, target_id, auth_kind, display_name, connected_by_member_id)
  values (p_workspace_id, p_issuer_site_id, btrim(p_target_id), p_auth_kind,
          btrim(coalesce(p_display_name, '')), v_me)
  returning * into c;
  return public.accounting_connection_json(c);
end;
$function$
