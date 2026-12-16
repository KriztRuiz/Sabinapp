BEGIN;
CREATE OR REPLACE FUNCTION public.is_public_business_media_path(p_path text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
  SELECT COALESCE(
    char_length(p_path) BETWEEN 1 AND 1024 AND (
      EXISTS (
        SELECT 1 FROM public.business_media m
        WHERE m.storage_bucket='business-media' AND m.storage_path=p_path
          AND split_part(p_path,'/',1)=m.business_id::text
          AND m.is_active IS TRUE AND public.is_public_business_eligible(m.business_id)
      ) OR EXISTS (
        SELECT 1 FROM public.business_items i
        WHERE i.image_storage_bucket='business-media' AND i.image_storage_path=p_path
          AND split_part(p_path,'/',1)=i.business_id::text
          AND i.is_active IS TRUE AND public.is_public_business_eligible(i.business_id)
      )
    ), false)
$function$;
CREATE OR REPLACE FUNCTION public.can_admin_read_business_media_path(p_path text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
  SELECT COALESCE(
    auth.uid() IS NOT NULL AND public.is_current_user_adult()
    AND public.is_profile_complete(auth.uid()) AND public.has_permission('admin.review_businesses')
    AND char_length(p_path) BETWEEN 1 AND 1024 AND (
      EXISTS (SELECT 1 FROM public.business_media m
        WHERE m.storage_bucket='business-media' AND m.storage_path=p_path
          AND split_part(p_path,'/',1)=m.business_id::text)
      OR EXISTS (SELECT 1 FROM public.business_items i
        WHERE i.image_storage_bucket='business-media' AND i.image_storage_path=p_path
          AND split_part(p_path,'/',1)=i.business_id::text)
    ),false)
$function$;
REVOKE ALL ON FUNCTION public.is_public_business_media_path(text), public.can_admin_read_business_media_path(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_public_business_media_path(text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_admin_read_business_media_path(text) TO authenticated, service_role;
CREATE POLICY l4_business_media_select_public_eligible ON storage.objects FOR SELECT TO anon, authenticated
USING (bucket_id='business-media' AND public.is_public_business_media_path(name));
CREATE POLICY l4_business_media_select_admin_referenced ON storage.objects FOR SELECT TO authenticated
USING (bucket_id='business-media' AND public.can_admin_read_business_media_path(name));
NOTIFY pgrst,'reload schema';
COMMIT;
