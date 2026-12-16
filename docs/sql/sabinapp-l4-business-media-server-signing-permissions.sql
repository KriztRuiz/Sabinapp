-- Apply only after beta uses the server-side signer.
BEGIN;
DROP POLICY IF EXISTS l4_business_media_select_public_eligible ON storage.objects;
REVOKE EXECUTE ON FUNCTION public.is_public_business_media_path(text) FROM PUBLIC, anon, authenticated;
DO $verify$
BEGIN
 IF has_function_privilege('anon','public.is_public_business_media_path(text)','EXECUTE')
 OR has_function_privilege('authenticated','public.is_public_business_media_path(text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.is_public_business_media_path(text)','EXECUTE')
 OR NOT has_function_privilege('service_role','public.get_eligible_business_media_paths(text[])','EXECUTE')
 OR has_function_privilege('anon','public.get_eligible_business_media_paths(text[])','EXECUTE')
 OR has_function_privilege('authenticated','public.get_eligible_business_media_paths(text[])','EXECUTE') THEN
   RAISE EXCEPTION 'Invalid server signing privileges';
 END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
