-- L4.6.7I.2I: pendiente de aplicar y verificar en Supabase Beta.
BEGIN;
ALTER POLICY ad_assets_owner_select ON storage.objects
USING (bucket_id = 'ad-assets' AND public.is_owned_business_folder((storage.foldername(name))[1]));
ALTER POLICY ad_assets_owner_insert ON storage.objects
WITH CHECK (bucket_id = 'ad-assets' AND public.is_owned_business_folder((storage.foldername(name))[1]));
ALTER POLICY ad_assets_owner_delete ON storage.objects
USING (bucket_id = 'ad-assets' AND public.is_owned_business_folder((storage.foldername(name))[1])
AND NOT EXISTS (SELECT 1 FROM public.ad_assets a WHERE a.storage_bucket = 'ad-assets' AND a.storage_path = objects.name));
ALTER POLICY business_media_owner_select ON storage.objects
USING (bucket_id = 'business-media' AND public.is_owned_business_folder((storage.foldername(name))[1]));
ALTER POLICY business_media_owner_insert ON storage.objects
WITH CHECK (bucket_id = 'business-media' AND public.is_owned_business_folder((storage.foldername(name))[1]));
ALTER POLICY business_media_owner_update ON storage.objects
USING (bucket_id = 'business-media' AND public.is_owned_business_folder((storage.foldername(name))[1]))
WITH CHECK (bucket_id = 'business-media' AND public.is_owned_business_folder((storage.foldername(name))[1]));
ALTER POLICY business_media_owner_delete ON storage.objects
USING (bucket_id = 'business-media' AND public.is_owned_business_folder((storage.foldername(name))[1]));
DO $check$
BEGIN
  IF (SELECT count(*) FROM pg_policies WHERE schemaname='storage' AND tablename='objects'
    AND policyname IN ('ad_assets_owner_select','ad_assets_owner_insert','ad_assets_owner_delete','business_media_owner_select','business_media_owner_insert','business_media_owner_update','business_media_owner_delete')
    AND (coalesce(qual,'') ILIKE '%is_owned_business_folder%' OR coalesce(with_check,'') ILIKE '%is_owned_business_folder%')) <> 7
    OR EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND (coalesce(qual,'') ILIKE '%b.owner_id%' OR coalesce(with_check,'') ILIKE '%b.owner_id%'))
    OR (SELECT count(*) FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND permissive='RESTRICTIVE' AND policyname IN ('l4_commercial_storage_adult_insert','l4_commercial_storage_adult_update','l4_commercial_storage_adult_delete','l4_commercial_storage_adult_select')) <> 4
    OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='ad_assets_owner_delete' AND qual ILIKE '%NOT%EXISTS%' AND qual ILIKE '%storage_path%')
  THEN RAISE EXCEPTION 'Verificacion de Storage fallida'; END IF;
END;
$check$;
COMMIT;
SELECT policyname, cmd, roles, permissive, qual, with_check
FROM pg_policies WHERE schemaname='storage' AND tablename='objects' ORDER BY policyname;
