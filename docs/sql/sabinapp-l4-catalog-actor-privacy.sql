BEGIN;
REVOKE SELECT ON TABLE public.tags, public.business_tags, public.home_sections, public.coupons FROM PUBLIC, anon, authenticated;
REVOKE SELECT (created_by,blocked_reason) ON public.tags FROM PUBLIC, anon, authenticated;
REVOKE SELECT (created_by) ON public.business_tags FROM PUBLIC, anon, authenticated;
REVOKE SELECT (created_by,updated_by) ON public.home_sections FROM PUBLIC, anon, authenticated;
REVOKE SELECT (created_by) ON public.coupons FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,name,slug,is_system,is_active,is_blocked,created_at,updated_at) ON public.tags TO anon, authenticated;
GRANT SELECT (business_id,tag_id,created_at) ON public.business_tags TO anon, authenticated;
GRANT SELECT (id,type,status,title,subtitle,description,cta_label,cta_url,display_order,starts_at,ends_at,created_at,updated_at) ON public.home_sections TO anon, authenticated;
GRANT SELECT (id,source,business_id,title,description,code,status,starts_at,ends_at,max_redemptions,per_user_limit,created_at,updated_at) ON public.coupons TO anon, authenticated;
ALTER POLICY l4_select_public ON public.business_tags USING (
 public.is_public_business_eligible(business_id) AND EXISTS (
 SELECT 1 FROM public.tags t WHERE t.id=business_tags.tag_id AND t.is_active IS TRUE AND t.is_blocked IS FALSE
 ));
CREATE POLICY l4_tags_adult_insert ON public.tags AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (public.is_current_user_adult() AND public.is_profile_complete(auth.uid()));
DO $verify$
DECLARE r text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF has_column_privilege(r,'public.tags','created_by','SELECT')
   OR has_column_privilege(r,'public.tags','blocked_reason','SELECT')
   OR has_column_privilege(r,'public.business_tags','created_by','SELECT')
   OR has_column_privilege(r,'public.home_sections','created_by','SELECT')
   OR has_column_privilege(r,'public.home_sections','updated_by','SELECT')
   OR has_column_privilege(r,'public.coupons','created_by','SELECT')
   OR NOT has_column_privilege(r,'public.tags','name','SELECT')
   OR NOT has_column_privilege(r,'public.business_tags','tag_id','SELECT') THEN
    RAISE EXCEPTION 'Invalid catalog ACL: %',r;
  END IF;
 END LOOP;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
