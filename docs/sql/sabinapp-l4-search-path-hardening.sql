BEGIN;
ALTER FUNCTION public.protect_telemetry_created_at() SET search_path TO pg_catalog, pg_temp;
ALTER FUNCTION public.slugify(text) SET search_path TO pg_catalog, pg_temp;
ALTER FUNCTION public.set_ad_updated_at() SET search_path TO pg_catalog, pg_temp;
ALTER FUNCTION public.normalize_business_review_log_before_insert() SET search_path TO pg_catalog, pg_temp;
COMMIT;
