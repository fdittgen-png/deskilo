-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_accounting_map_v1(p_map_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.accounting_maps;
  c public.accounting_connections;
begin
  select * into m from public.accounting_maps where id = p_map_id;
  if m.id is null then raise exception 'unknown mapping' using errcode = 'P0002'; end if;
  if exists (select 1 from public.accounting_connections k where k.id = m.connection_id and k.target_id = 'hmrc_mtd') then
    raise exception 'an HMRC connection has its own doors' using errcode = '22023';
  end if;
  perform public.accounting_connector_actor(m.workspace_id, 'manageBilling');
  delete from public.accounting_maps where id = m.id;
  select * into c from public.accounting_connections where id = m.connection_id;
  return public.accounting_connection_json(c);
end;
$function$
