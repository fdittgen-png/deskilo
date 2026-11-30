-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_book_export_v1(p_workspace_id uuid, p_format_id text, p_from date, p_to date, p_sha256 text, p_bytes bigint, p_rows integer, p_documents integer, p_declared jsonb DEFAULT '{}'::jsonb, p_profile_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  e public.book_exports;
  v_closed boolean;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- The client logs every accounting export it makes; a space that keeps
  -- neither accounting periods nor accounting transfers logs nothing.
  if not (public.feature_effective(p_workspace_id, 'accountingPeriods')
          or public.feature_effective(p_workspace_id, 'accountingConnectors')) then
    return jsonb_build_object('logged', false);
  end if;
  if not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'you may not export the books' using errcode = 'DKN01';
  end if;
  if p_to < p_from then raise exception 'the period ends before it starts' using errcode = 'DKG07', detail = 'period_order'; end if;
  -- a profile of the business, active or retired since
  if p_profile_id is not null and not exists (
       select 1 from public.accounting_export_profiles x where x.id = p_profile_id and x.workspace_id = p_workspace_id) then
    raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
  end if;
  -- closed when every day of the export lies inside closed periods
  select not exists (
      select 1 from generate_series(p_from, p_to, make_interval(days => 1)) d
       where not public.book_period_closed(p_workspace_id, d::date)) into v_closed;
  insert into public.book_exports
    (workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count,
     closed_period, exported_by_member_id, profile_id)
  values (p_workspace_id, btrim(p_format_id), p_from, p_to, lower(p_sha256), p_bytes, p_rows, p_documents,
          v_closed, v_me, p_profile_id)
  returning * into e;
  -- #3336 -- what this server established (the actor, the bytes' digest, the
  -- counts) beside what the client declared about its renderer, kept apart
  perform public.record_provenance(p_workspace_id, 'book_export', e.id,
    jsonb_build_object('exported_by_member_id', v_me, 'format_id', btrim(p_format_id)),
    case when jsonb_typeof(p_declared) = 'object' then p_declared else '{}'::jsonb end,
    jsonb_build_object('sha256', lower(p_sha256), 'bytes', p_bytes, 'rows', p_rows, 'documents', p_documents));
  return jsonb_build_object('logged', true, 'id', e.id, 'closed_period', e.closed_period, 'exported_at', e.exported_at);
end;
$function$
