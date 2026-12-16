BEGIN;
CREATE OR REPLACE FUNCTION public.get_eligible_business_media_paths(p_paths text[])
RETURNS TABLE(path text)
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
 SELECT DISTINCT o.name
 FROM storage.objects o
 WHERE cardinality(p_paths) BETWEEN 1 AND 100
 AND o.bucket_id='business-media'
 AND o.name=ANY(p_paths)
 AND public.is_public_business_media_path(o.name)
$function$;
REVOKE ALL ON FUNCTION public.get_eligible_business_media_paths(text[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_eligible_business_media_paths(text[]) TO service_role;
NOTIFY pgrst,'reload schema';
COMMIT;
