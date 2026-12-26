-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_workspace_public_page(p_workspace uuid, p_document jsonb, p_published boolean, p_mode text DEFAULT 'replace'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare k text; v jsonb; v_doc jsonb; v_changes jsonb := '{}'::jsonb;
begin
 perform public.mcp_require_native();
 if auth.uid() is null or not public.is_owner_of(p_workspace) then raise exception 'owner required' using errcode = 'P0001'; end if;
 if p_document is null or jsonb_typeof(p_document)<>'object' or octet_length(p_document::text)>20000
  or p_published is null or p_mode is null or p_mode not in ('replace','patch') then
  raise exception 'invalid public page' using errcode = 'P0001';
 end if;
 for k,v in select * from jsonb_each(p_document) loop
  if k not in ('host_type','description','address','email','phone','website','image_url','plan_url','plans','latitude','longitude','amenities','accessibility','opening_hours') then
   raise exception 'invalid public field' using errcode = 'P0001';
  end if;
  if v = 'null'::jsonb then
   v_changes := v_changes || jsonb_build_object(k,null);
  elsif k in ('amenities','accessibility') then
   if jsonb_typeof(v)<>'array' then raise exception 'invalid public facts' using errcode='P0001'; end if;
   if jsonb_array_length(v)>jsonb_array_length(public.public_profile_facets_catalogue()->k)
    or exists(select 1 from jsonb_array_elements(v) item where jsonb_typeof(item)<>'string'
      or not (public.public_profile_facets_catalogue()->k) ? (item #>> '{}'))
    or (select count(distinct item) from jsonb_array_elements(v) item)<>jsonb_array_length(v) then
     raise exception 'invalid public facts' using errcode='P0001'; end if;
   v_changes := v_changes || jsonb_build_object(k,v);
  elsif k in ('latitude','longitude') then
   if jsonb_typeof(v) not in ('number','string') then raise exception 'invalid coordinates' using errcode = 'P0001'; end if;
   if v #>> '{}' = '' then
    v_changes := v_changes || jsonb_build_object(k,null);
   elsif v #>> '{}' !~ '^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?$' then
    raise exception 'invalid coordinates' using errcode = 'P0001';
   else
    v_changes := v_changes || jsonb_build_object(k,(v #>> '{}')::numeric);
   end if;
  else
   if jsonb_typeof(v)<>'string' or length(v #>> '{}')>4000 then raise exception 'invalid public field' using errcode = 'P0001'; end if;
   if k in ('website','image_url','plan_url') and v #>> '{}'<>'' and v #>> '{}' !~ '^https://[^[:space:]@]+$'
    then raise exception 'public links require HTTPS' using errcode = 'P0001'; end if;
   v_changes := v_changes || jsonb_build_object(k,v);
  end if;
 end loop;
 -- Serialize read/merge/write even when the page row has not been created yet.
 perform 1 from public.workspaces where id=p_workspace for update;
 v_doc := case when p_mode='patch' then
  coalesce((select document from public.workspace_public_pages where workspace_id=p_workspace for update),'{}'::jsonb)
  else '{}'::jsonb end;
 v_doc := jsonb_strip_nulls(v_doc || v_changes);
 if public.feature_effective(p_workspace,'placeBooking') and nullif(v_changes->>'opening_hours','') is not null then
  raise exception 'opening hours follow availability' using errcode='P0001'; end if;
 if octet_length(v_doc::text)>20000 then raise exception 'invalid public page' using errcode = 'P0001'; end if;
 if v_doc ? 'host_type' and v_doc->>'host_type' not in ('association','company','person') then
  raise exception 'invalid host type' using errcode = 'P0001'; end if;
 if coalesce(v_doc->>'latitude','')<>'' or coalesce(v_doc->>'longitude','')<>'' then
  if (v_doc->>'latitude')::numeric not between -90 and 90 or (v_doc->>'longitude')::numeric not between -180 and 180
   or nullif(v_doc->>'latitude','') is null or nullif(v_doc->>'longitude','') is null then raise exception 'invalid coordinates' using errcode = 'P0001'; end if;
  v_doc := v_doc || jsonb_build_object('latitude',(v_doc->>'latitude')::numeric,'longitude',(v_doc->>'longitude')::numeric);
 else
  v_doc := v_doc - 'latitude' - 'longitude';
 end if;
 insert into public.workspace_public_pages(workspace_id,document,published) values(p_workspace,v_doc,p_published)
 on conflict(workspace_id) do update set document=excluded.document,published=excluded.published;
 perform public.feature_flags_write(p_workspace, jsonb_build_object('publicListings', p_published), null,
  '{"source": "by_hand", "place": "public_page"}'::jsonb);
 if not p_published then delete from public.public_workspace_cards where workspace_id=p_workspace; end if;
 return public.public_workspace_document(p_workspace);
end;
$function$
