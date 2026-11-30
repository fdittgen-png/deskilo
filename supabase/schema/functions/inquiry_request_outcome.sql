-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inquiry_request_outcome(p_kind text, p_request_id uuid, p_digest text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_row public.space_inquiry_messages;
begin
  if p_request_id is null then return null; end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'inquiry_request:' || coalesce(auth.uid()::text, '') || ':' || p_request_id::text, 0));
  select * into v_row from public.space_inquiry_messages
   where author_user_id = auth.uid() and request_id = p_request_id;
  if v_row.id is null then return null; end if;
  if v_row.request_digest is distinct from p_digest then
    raise exception 'this request id was used for another message' using errcode = '22023';
  end if;
  return case when p_kind = 'start' then v_row.inquiry_id else v_row.id end;
end;
$function$
