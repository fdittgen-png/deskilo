CREATE OR REPLACE FUNCTION public.storage_path_columns()
 RETURNS TABLE(table_name text, column_name text, bucket text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values
    ('conversations', 'avatar_path', 'avatars'),
    ('invoice_originals', 'path', 'invoice-originals'),
    ('levels', 'background_path', 'floor-plans'),
    ('plan_images', 'storage_path', 'floor-plans'),
    ('profiles', 'avatar_path', 'avatars'),
    ('tax_exemption_certificates', 'file_path', 'documents');
$function$
