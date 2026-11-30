CREATE OR REPLACE FUNCTION public.national_channel_from_verifactu()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce((public.issuing_gate_of('ES') ->> 'national_channel_required')::boolean, false) then
    perform public.record_national_channel_acceptance_v1(
      new.workspace_id, 'ES', 'es_verifactu',
      case when (select w.environment from public.workspaces w where w.id = new.workspace_id) = 'prod'
           then 'production' else 'sandbox' end,
      jsonb_build_object('verifactu_record_id', new.id, 'huella', new.huella,
                         'detail', new.submission_detail),
      now());
  end if;
  return new;
end;
$function$
