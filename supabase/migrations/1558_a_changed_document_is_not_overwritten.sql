-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (set_invoice_pdf_template stays and does what it does; what an app of before stores with it is noticed by the new save, which
--  compares with what is stored)
--
-- Two people who change the same printed document do not overwrite each other unnoticed.
--
--   * All designs of a business are one stored value. set_invoice_pdf_template_v2 saves the changed parts of it alone: a document in
--     one language with its bands and its layout, one text of the business in one language, or the place of the address.
--   * The page names what it showed of each part when it was opened. Under the lock of the business each is compared with what is
--     stored now; when one is different by now, nothing is written and the refusal (DK409) names each such part and what it is now.
--     A part of which both wrote the same is no conflict.
--   * Who changed a part and when is said when the save that wrote what is stored now is known from its request. When something else
--     wrote it, an app of before or a configuration that was taken over, only that it changed is said.
--   * Whatever else the stored value holds stays as it is, a key that this version does not know included.
--   * The right and the check of the function are those of set_invoice_pdf_template, asked about the value that would be stored.

-- ── the parts ───────────────────────────────────────────────────────────────────────────────────────────────
-- Where the bands of a document stand in the stored designs. The documents that are not named here stand under "docs", each under its
-- own id, so that a new one needs no change of the server. Null for a word that names no document.
create or replace function public.document_design_place(p_document text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_document = 'invoice' then 'root'
    when p_document = 'proforma' then 'proforma'
    when p_document = 'statement' then 'statement'
    when p_document ~ '^r[1-9]$' then 'reminders'
    when p_document ~ '^r[0-9]+$' then null
    when p_document ~ '^[a-z][a-z0-9_]*$' then 'docs'
  end;
$function$;
revoke execute on function public.document_design_place(text) from public, anon, authenticated;
comment on function public.document_design_place(text) is 'Where the bands of a printed document stand in the stored designs of a business.';

-- A part by its name: "design:<language>:<document>", "text:<language>:<key>" or "address_window"; the default language is the empty
-- word. Null when the name is none of them.
create or replace function public.document_design_part(p_part text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_part = 'address_window' then jsonb_build_object('sort', 'address_window', 'lang', '')
    when m is null or m[2] !~ '^([a-z]{2,3}(-[A-Za-z0-9]+)*)?$' then null
    when m[1] = 'text' then jsonb_build_object('sort', 'text', 'lang', m[2], 'name', m[3])
    when public.document_design_place(m[3]) is not null then
      jsonb_build_object('sort', 'design', 'lang', m[2], 'name', m[3], 'place', public.document_design_place(m[3]))
  end
  from (select regexp_match(p_part, '^(design|text):([^:]*):(.+)$') as m) x;
$function$;
revoke execute on function public.document_design_part(text) from public, anon, authenticated;
comment on function public.document_design_part(text) is 'What the name of a part of the stored designs says: its sort, its language and its document or key.';

-- [p_value] of a part in the form in which two of them are the same: what is absent, null or an empty text is left out, and a part
-- of which nothing is left is null.
create or replace function public.document_design_plain(p_part text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_part like 'design:%' then
      (select jsonb_object_agg(k, p_value -> k)
         from unnest(array['header', 'body', 'footer', 'continuation', 'layout']) k
        where jsonb_typeof(p_value -> k) = 'string' and p_value ->> k <> '')
    when jsonb_typeof(p_value) = 'string' and p_value <> '""'::jsonb then p_value end;
$function$;
revoke execute on function public.document_design_plain(text, jsonb) from public, anon, authenticated;
comment on function public.document_design_plain(text, jsonb) is 'A part of the stored designs in the form in which two of them are compared; null when it says nothing.';

-- What [p_designs] have for a part, as document_design_plain writes it. The oldest designs keep the band above the invoice as "intro".
create or replace function public.document_design_held(p_designs jsonb, p_part text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_part jsonb := public.document_design_part(p_part);
  v_name text := v_part ->> 'name';
  v_own jsonb;
  v_bands jsonb;
begin
  if v_part ->> 'sort' = 'address_window' then
    return public.document_design_plain(p_part, p_designs -> 'address_window');
  end if;
  v_own := case when v_part ->> 'lang' = '' then p_designs else p_designs -> 'i18n' -> (v_part ->> 'lang') end;
  if v_part ->> 'sort' = 'text' then
    return public.document_design_plain(p_part, v_own -> 'texts' -> v_name);
  end if;
  v_bands := case v_part ->> 'place'
    when 'root' then case when jsonb_typeof(v_own -> 'header') = 'string' then v_own
                          else v_own || jsonb_build_object('header', v_own -> 'intro') end
    when 'reminders' then v_own -> 'reminders' -> (substr(v_name, 2)::integer - 1)
    when 'docs' then v_own -> 'docs' -> v_name
    else v_own -> (v_part ->> 'place') end;
  return public.document_design_plain(p_part,
    case when jsonb_typeof(v_bands) = 'object' then v_bands else '{}'::jsonb end || jsonb_build_object('layout', v_own -> 'layouts' -> v_name));
end;
$function$;
revoke execute on function public.document_design_held(jsonb, text) from public, anon, authenticated;
comment on function public.document_design_held(jsonb, text) is 'What the stored designs of a business have for one part.';

-- [p_designs] with the part saying [p_value]. Everything else stays, what stands beside the bands of the document included.
create or replace function public.document_design_put(p_designs jsonb, p_part text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_part jsonb := public.document_design_part(p_part);
  v_lang text := v_part ->> 'lang';
  v_name text := v_part ->> 'name';
  v_place text := v_part ->> 'place';
  v_own jsonb;
  v_bands jsonb;
  v_held jsonb;
  v_list jsonb;
  -- "texts" or "layouts", with the entry of this part
  v_map text;
  v_entry jsonb;
begin
  if v_part ->> 'sort' = 'address_window' then
    return (p_designs - 'address_window')
      || case when public.document_design_plain(p_part, p_value) is null then '{}'::jsonb else jsonb_build_object('address_window', p_value) end;
  end if;
  v_own := case when v_lang = '' then p_designs else p_designs -> 'i18n' -> v_lang end;
  if jsonb_typeof(v_own) is distinct from 'object' then
    v_own := '{}'::jsonb;
  end if;
  if v_part ->> 'sort' = 'text' then
    v_map := 'texts';
    -- an empty text is a text that was made and says nothing yet
    v_entry := case when jsonb_typeof(p_value) = 'string' then p_value end;
  else
    v_map := 'layouts';
    v_entry := public.document_design_plain(p_part, p_value) -> 'layout';
    select jsonb_object_agg(k, coalesce(p_value ->> k, '')) into v_bands from unnest(array['header', 'body', 'footer', 'continuation']) k;
    if v_place = 'root' then
      v_own := (v_own - 'intro') || v_bands;
    elsif v_place = 'reminders' then
      v_list := case when jsonb_typeof(v_own -> 'reminders') = 'array' then v_own -> 'reminders' else '[]'::jsonb end;
      -- a level may be written before the ones under it
      while jsonb_array_length(v_list) < substr(v_name, 2)::integer loop
        v_list := v_list || jsonb_build_array('{}'::jsonb);
      end loop;
      v_held := v_list -> (substr(v_name, 2)::integer - 1);
      v_own := v_own || jsonb_build_object('reminders', jsonb_set(v_list, array[(substr(v_name, 2)::integer - 1)::text],
        case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands));
    elsif v_place = 'docs' then
      v_held := v_own -> 'docs' -> v_name;
      v_own := v_own || jsonb_build_object('docs',
        case when jsonb_typeof(v_own -> 'docs') = 'object' then v_own -> 'docs' else '{}'::jsonb end
        || jsonb_build_object(v_name, case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands));
    else
      v_held := v_own -> v_place;
      v_own := v_own || jsonb_build_object(v_place, case when jsonb_typeof(v_held) = 'object' then v_held else '{}'::jsonb end || v_bands);
    end if;
  end if;
  v_held := case when jsonb_typeof(v_own -> v_map) = 'object' then v_own -> v_map else '{}'::jsonb end;
  v_held := case when v_entry is null then v_held - v_name else v_held || jsonb_build_object(v_name, v_entry) end;
  v_own := case when v_held = '{}'::jsonb then v_own - v_map else v_own || jsonb_build_object(v_map, v_held) end;
  if v_lang = '' then
    return v_own;
  end if;
  return p_designs || jsonb_build_object('i18n',
    case when jsonb_typeof(p_designs -> 'i18n') = 'object' then p_designs -> 'i18n' else '{}'::jsonb end || jsonb_build_object(v_lang, v_own));
end;
$function$;
revoke execute on function public.document_design_put(jsonb, text, jsonb) from public, anon, authenticated;
comment on function public.document_design_put(jsonb, text, jsonb) is 'The stored designs of a business with one part replaced; everything else stays.';

-- Who wrote what is stored now of one part, and when: the last finished request of [p_operation] whose answer notes [p_written], the
-- digest of what it wrote, under "changed" for [p_part]. Null when no request did.
create or replace function public.request_change_written(p_workspace_id uuid, p_operation text, p_part text, p_written text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
  select jsonb_build_object('at', r.created_datetime, 'by', r.created_by_user) -- real time: when it was really saved
    from public.purchase_requests r
   where r.workspace_id = p_workspace_id and r.operation = p_operation and r.result -> 'changed' ->> p_part = p_written
   order by r.created_datetime desc limit 1; -- real time: the last one that was sent
$fn$;
revoke execute on function public.request_change_written(uuid, text, text, text) from public, anon, authenticated;
comment on function public.request_change_written(uuid, text, text, text) is 'Who wrote what is stored now of one part, and when, read from the finished requests; null when none did.';

-- ── the save ────────────────────────────────────────────────────────────────────────────────────────────────
-- Stores the parts in [p_changes], each when it is still what [p_seen] says the page showed, all of them or none. The answer notes
-- under each part it changed the digest of what it wrote: by it a later refusal knows whose save the stored part is of.
create or replace function public.set_invoice_pdf_template_v2(p_workspace_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_parts text[];
  v_digest text;
  v_done jsonb;
  v_held jsonb;
  v_next jsonb;
  v_was jsonb;
  v_will jsonb;
  v_now jsonb;
  v_notes jsonb;
  v_part text;
begin
  if not public.has_permission(p_workspace_id, 'designDocuments') then
    raise exception 'not allowed to design the documents' using errcode = 'DKN01';
  end if;
  select coalesce(array_agg(k order by k collate "C"), '{}') into v_parts
    from jsonb_object_keys(case when jsonb_typeof(p_changes) = 'object' then p_changes else '{}'::jsonb end) k
   where public.document_design_part(k) is not null;
  perform public.seen_changes_check(p_seen, p_changes, v_parts, '{}'::jsonb, false);
  select v.key into v_part
    from (select * from jsonb_each(p_seen) union all select * from jsonb_each(p_changes)) v
   where jsonb_typeof(v.value) <> 'null'
     and case when v.key not like 'design:%' then jsonb_typeof(v.value) <> 'string'
              when jsonb_typeof(v.value) <> 'object' then true
              else exists (select 1 from jsonb_each(v.value) b
                            where b.key not in ('header', 'body', 'footer', 'continuation', 'layout')
                               or jsonb_typeof(b.value) not in ('string', 'null')) end
   order by v.key collate "C" limit 1;
  if v_part is not null then
    raise exception 'a design is made of texts: %', v_part using errcode = 'DKX02', detail = 'value_malformed';
  end if;
  v_digest := md5(p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'document_designs_save', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  select case when jsonb_typeof(w.invoice_pdf_template) = 'object' then w.invoice_pdf_template else '{}'::jsonb end into v_held
    from public.workspaces w where w.id = p_workspace_id for update;
  select jsonb_object_agg(k, public.document_design_plain(k, p_seen -> k)),
         jsonb_object_agg(k, public.document_design_plain(k, p_changes -> k)),
         jsonb_object_agg(k, public.document_design_held(v_held, k))
    into v_was, v_will, v_now from unnest(v_parts) k;
  -- the save that wrote what is stored now, for the parts that are not what the page showed
  select jsonb_object_agg(k, public.request_change_written(p_workspace_id, 'document_designs_save', k, md5((v_now -> k)::text)))
    into v_notes from unnest(v_parts) k where v_was -> k <> v_now -> k and v_will -> k <> v_now -> k;
  perform public.moved_values_refuse(p_workspace_id, v_parts, '{}'::jsonb,
    v_now || jsonb_build_object('value_changes', coalesce(v_notes, '{}'::jsonb)), v_was, v_will, v_now, '{}'::jsonb);
  v_next := v_held;
  foreach v_part in array v_parts loop
    -- a design that says what is stored is not written again; an empty text may be a text that was only made
    if v_part not like 'design:%' or v_will -> v_part <> v_now -> v_part then
      v_next := public.document_design_put(v_next, v_part, p_changes -> v_part);
    end if;
  end loop;
  if not jsonb_path_query_array(v_next - 'address_window', 'strict $.** ? (@.type() == "string" && @ != "")')
         <@ jsonb_path_query_array(v_held, 'strict $.** ? (@.type() == "string" && @ != "")') then
    perform public.require_feature(p_workspace_id, 'invoicePdfTemplate');
  end if;
  if v_next <> v_held then
    update public.workspaces set invoice_pdf_template = v_next where id = p_workspace_id;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'document_designs_save', v_digest, jsonb_build_object('changed',
    coalesce((select jsonb_object_agg(k, md5((v_will -> k)::text)) from unnest(v_parts) k where v_will -> k <> v_now -> k), '{}'::jsonb)));
end;
$function$;
revoke execute on function public.set_invoice_pdf_template_v2(uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.set_invoice_pdf_template_v2(uuid, uuid, jsonb, jsonb) to authenticated;
comment on function public.set_invoice_pdf_template_v2(uuid, uuid, jsonb, jsonb) is 'Saves the changed parts of the designs of the printed documents when each is still what the page showed; refuses with DK409 and names the ones that moved.';

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1558);
