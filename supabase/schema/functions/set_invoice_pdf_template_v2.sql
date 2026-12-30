-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_invoice_pdf_template_v2(p_workspace_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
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
  select jsonb_object_agg(k, (
           select jsonb_build_object('at', r.created_datetime, 'by', r.created_by_user) from public.purchase_requests r
            where r.workspace_id = p_workspace_id and r.operation = 'document_designs_save'
              and r.result -> 'changed' ->> k = md5((v_now -> k)::text)
            order by r.created_datetime desc limit 1))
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
$function$
