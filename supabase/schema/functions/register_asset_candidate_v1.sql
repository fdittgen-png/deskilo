-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.register_asset_candidate_v1(p_workspace_id uuid, p_purchase_id uuid, p_line_no integer, p_description text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_line uuid;
begin
  perform public.asset_actor(p_workspace_id, false);
  select l.id into v_line from public.purchase_lines l
   where l.workspace_id = p_workspace_id and l.purchase_id = p_purchase_id and l.line_no = p_line_no;
  if v_line is null then raise exception 'unknown purchase line'; end if;
  return public.register_asset_candidate_v1(p_workspace_id, v_line, p_description, p_request_id);
end;
$function$

CREATE OR REPLACE FUNCTION public.register_asset_candidate_v1(p_workspace_id uuid, p_purchase_line_id uuid, p_description text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  l public.purchase_lines;
  d public.purchase_documents;
  a public.workspace_assets;
  v_description text := btrim(coalesce(p_description, ''));
  v_cost bigint;
  v_result jsonb;
begin
  v_me := public.asset_actor(p_workspace_id, false);
  v_digest := md5(v_me::text || coalesce(p_purchase_line_id::text, '') || v_description);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'asset_register', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.purchase_lines
   where id = p_purchase_line_id and workspace_id = p_workspace_id;
  if l.id is null then raise exception 'unknown purchase line'; end if;
  select * into d from public.purchase_documents
   where id = l.purchase_id and workspace_id = p_workspace_id;
  if d.state in ('rejected', 'cancelled') then
    raise exception 'a rejected or cancelled purchase registers no equipment';
  end if;
  if l.recognition_kind <> 'asset' then
    raise exception 'the line is not classified as long-lasting equipment';
  end if;
  if v_description = '' then v_description := left(btrim(l.description), 200); end if;
  if v_description = '' then raise exception 'name the equipment'; end if;
  if exists (select 1 from public.workspace_assets x where x.purchase_line_id = l.id) then
    raise exception 'this line is already registered';
  end if;
  -- Net plus the tax that is not recovered; unknown while the deductible
  -- share is not qualified.
  v_cost := case when l.recoverable_tax_cents is null then null
                 else l.gross_cents - l.recoverable_tax_cents end;

  insert into public.workspace_assets
    (workspace_id, asset_number, description, purchase_line_id, currency, acquisition_cost_cents, created_by_member_id)
  values (p_workspace_id,
          coalesce((select max(x.asset_number) from public.workspace_assets x where x.workspace_id = p_workspace_id), 0) + 1,
          left(v_description, 200), l.id, d.currency, v_cost, v_me)
  returning * into a;

  v_result := public.workspace_asset_json(a);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'asset_register', v_digest, v_result);
end;
$function$
