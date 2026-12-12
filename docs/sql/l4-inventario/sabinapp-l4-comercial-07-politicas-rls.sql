-- Captura de 141 politicas; no elimina politicas adicionales no inventariadas.

-- Requiere funciones auxiliares, esquema base y permisos de administracion de Storage.

BEGIN;

SET LOCAL search_path = pg_catalog, public, storage, pg_temp;

DROP POLICY IF EXISTS "ad_assets_manage_admin" ON "public"."ad_assets";

CREATE POLICY "ad_assets_manage_admin" ON "public"."ad_assets" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_permission('admin.manage_ads'::text))
WITH CHECK (has_permission('admin.manage_ads'::text));

DROP POLICY IF EXISTS "ad_assets_select_owner" ON "public"."ad_assets";

CREATE POLICY "ad_assets_select_owner" ON "public"."ad_assets" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((EXISTS ( SELECT 1
   FROM ad_campaigns c
  WHERE ((c.id = ad_assets.campaign_id) AND is_business_owner(c.advertiser_business_id)))));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."ad_assets";

CREATE POLICY "l4_adult_delete" ON "public"."ad_assets" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."ad_assets";

CREATE POLICY "l4_adult_insert" ON "public"."ad_assets" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."ad_assets";

CREATE POLICY "l4_adult_private_select" ON "public"."ad_assets" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."ad_assets";

CREATE POLICY "l4_adult_update" ON "public"."ad_assets" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "ad_campaigns_manage_admin" ON "public"."ad_campaigns";

CREATE POLICY "ad_campaigns_manage_admin" ON "public"."ad_campaigns" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_permission('admin.manage_ads'::text))
WITH CHECK (has_permission('admin.manage_ads'::text));

DROP POLICY IF EXISTS "ad_campaigns_select_owner" ON "public"."ad_campaigns";

CREATE POLICY "ad_campaigns_select_owner" ON "public"."ad_campaigns" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (is_business_owner(advertiser_business_id));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."ad_campaigns";

CREATE POLICY "l4_adult_delete" ON "public"."ad_campaigns" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."ad_campaigns";

CREATE POLICY "l4_adult_insert" ON "public"."ad_campaigns" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."ad_campaigns";

CREATE POLICY "l4_adult_private_select" ON "public"."ad_campaigns" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."ad_campaigns";

CREATE POLICY "l4_adult_update" ON "public"."ad_campaigns" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "ad_payments_manage_admin" ON "public"."ad_payments";

CREATE POLICY "ad_payments_manage_admin" ON "public"."ad_payments" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_permission('admin.manage_ads'::text))
WITH CHECK (has_permission('admin.manage_ads'::text));

DROP POLICY IF EXISTS "ad_payments_select_owner" ON "public"."ad_payments";

CREATE POLICY "ad_payments_select_owner" ON "public"."ad_payments" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((EXISTS ( SELECT 1
   FROM ad_campaigns c
  WHERE ((c.id = ad_payments.campaign_id) AND is_business_owner(c.advertiser_business_id)))));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."ad_payments";

CREATE POLICY "l4_adult_delete" ON "public"."ad_payments" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."ad_payments";

CREATE POLICY "l4_adult_insert" ON "public"."ad_payments" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."ad_payments";

CREATE POLICY "l4_adult_private_select" ON "public"."ad_payments" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."ad_payments";

CREATE POLICY "l4_adult_update" ON "public"."ad_payments" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "ad_settings_manage_admin" ON "public"."ad_settings";

CREATE POLICY "ad_settings_manage_admin" ON "public"."ad_settings" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_permission('admin.manage_ads'::text))
WITH CHECK (has_permission('admin.manage_ads'::text));

DROP POLICY IF EXISTS "ad_settings_select_public" ON "public"."ad_settings";

CREATE POLICY "ad_settings_select_public" ON "public"."ad_settings" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (true);

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."ad_settings";

CREATE POLICY "l4_adult_delete" ON "public"."ad_settings" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."ad_settings";

CREATE POLICY "l4_adult_insert" ON "public"."ad_settings" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."ad_settings";

CREATE POLICY "l4_adult_update" ON "public"."ad_settings" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_change_events_insert_owner" ON "public"."business_change_events";

CREATE POLICY "business_change_events_insert_owner" ON "public"."business_change_events" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((actor_id = auth.uid()) AND (business_id IS NOT NULL) AND is_business_owner(business_id)));

DROP POLICY IF EXISTS "business_change_events_select_admin" ON "public"."business_change_events";

CREATE POLICY "business_change_events_select_admin" ON "public"."business_change_events" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (has_permission('admin.review_businesses'::text));

DROP POLICY IF EXISTS "business_change_events_update_admin" ON "public"."business_change_events";

CREATE POLICY "business_change_events_update_admin" ON "public"."business_change_events" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (has_permission('admin.review_businesses'::text))
WITH CHECK (has_permission('admin.review_businesses'::text));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_change_events";

CREATE POLICY "l4_adult_delete" ON "public"."business_change_events" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_change_events";

CREATE POLICY "l4_adult_insert" ON "public"."business_change_events" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."business_change_events";

CREATE POLICY "l4_adult_private_select" ON "public"."business_change_events" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_change_events";

CREATE POLICY "l4_adult_update" ON "public"."business_change_events" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_hours_delete_owner_or_admin" ON "public"."business_hours";

CREATE POLICY "business_hours_delete_owner_or_admin" ON "public"."business_hours" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_hours_insert_owner_or_admin" ON "public"."business_hours";

CREATE POLICY "business_hours_insert_owner_or_admin" ON "public"."business_hours" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_hours_update_owner_or_admin" ON "public"."business_hours";

CREATE POLICY "business_hours_update_owner_or_admin" ON "public"."business_hours" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_hours";

CREATE POLICY "l4_adult_delete" ON "public"."business_hours" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_hours";

CREATE POLICY "l4_adult_insert" ON "public"."business_hours" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_hours";

CREATE POLICY "l4_adult_update" ON "public"."business_hours" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_hours";

CREATE POLICY "l4_select_private_adult" ON "public"."business_hours" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_hours";

CREATE POLICY "l4_select_public" ON "public"."business_hours" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING ((EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_hours.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now()))))));

DROP POLICY IF EXISTS "business_items_delete_owner_or_admin" ON "public"."business_items";

CREATE POLICY "business_items_delete_owner_or_admin" ON "public"."business_items" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_items_insert_owner_or_admin" ON "public"."business_items";

CREATE POLICY "business_items_insert_owner_or_admin" ON "public"."business_items" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_items_update_owner_or_admin" ON "public"."business_items";

CREATE POLICY "business_items_update_owner_or_admin" ON "public"."business_items" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_items";

CREATE POLICY "l4_adult_delete" ON "public"."business_items" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_items";

CREATE POLICY "l4_adult_insert" ON "public"."business_items" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_items";

CREATE POLICY "l4_adult_update" ON "public"."business_items" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_items";

CREATE POLICY "l4_select_private_adult" ON "public"."business_items" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_items";

CREATE POLICY "l4_select_public" ON "public"."business_items" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((is_active IS TRUE) AND (EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_items.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now())))))));

DROP POLICY IF EXISTS "business_locations_delete_owner_or_admin" ON "public"."business_locations";

CREATE POLICY "business_locations_delete_owner_or_admin" ON "public"."business_locations" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_locations_insert_owner_or_admin" ON "public"."business_locations";

CREATE POLICY "business_locations_insert_owner_or_admin" ON "public"."business_locations" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_locations_update_owner_or_admin" ON "public"."business_locations";

CREATE POLICY "business_locations_update_owner_or_admin" ON "public"."business_locations" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_locations";

CREATE POLICY "l4_adult_delete" ON "public"."business_locations" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_locations";

CREATE POLICY "l4_adult_insert" ON "public"."business_locations" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_locations";

CREATE POLICY "l4_adult_update" ON "public"."business_locations" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_locations";

CREATE POLICY "l4_select_private_adult" ON "public"."business_locations" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_locations";

CREATE POLICY "l4_select_public" ON "public"."business_locations" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((is_public IS TRUE) AND (EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_locations.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now())))))));

DROP POLICY IF EXISTS "business_media_delete_owner_or_admin" ON "public"."business_media";

CREATE POLICY "business_media_delete_owner_or_admin" ON "public"."business_media" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_media_insert_owner_or_admin" ON "public"."business_media";

CREATE POLICY "business_media_insert_owner_or_admin" ON "public"."business_media" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_media_update_owner_or_admin" ON "public"."business_media";

CREATE POLICY "business_media_update_owner_or_admin" ON "public"."business_media" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_media";

CREATE POLICY "l4_adult_delete" ON "public"."business_media" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_media";

CREATE POLICY "l4_adult_insert" ON "public"."business_media" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_media";

CREATE POLICY "l4_adult_update" ON "public"."business_media" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_media";

CREATE POLICY "l4_select_private_adult" ON "public"."business_media" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_media";

CREATE POLICY "l4_select_public" ON "public"."business_media" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((is_active IS TRUE) AND (EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_media.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now())))))));

DROP POLICY IF EXISTS "business_member_permissions_select_self_owner_or_admin" ON "public"."business_member_permissions";

CREATE POLICY "business_member_permissions_select_self_owner_or_admin" ON "public"."business_member_permissions" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (((EXISTS ( SELECT 1
   FROM business_members bm
  WHERE ((bm.id = business_member_permissions.business_member_id) AND ((bm.user_id = auth.uid()) OR is_business_owner(bm.business_id))))) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_member_permissions_write_owner_or_admin" ON "public"."business_member_permissions";

CREATE POLICY "business_member_permissions_write_owner_or_admin" ON "public"."business_member_permissions" AS PERMISSIVE FOR ALL TO "authenticated"
USING (((EXISTS ( SELECT 1
   FROM business_members bm
  WHERE ((bm.id = business_member_permissions.business_member_id) AND is_business_owner(bm.business_id)))) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((EXISTS ( SELECT 1
   FROM business_members bm
  WHERE ((bm.id = business_member_permissions.business_member_id) AND is_business_owner(bm.business_id)))) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_member_permissions";

CREATE POLICY "l4_adult_delete" ON "public"."business_member_permissions" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_member_permissions";

CREATE POLICY "l4_adult_insert" ON "public"."business_member_permissions" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."business_member_permissions";

CREATE POLICY "l4_adult_private_select" ON "public"."business_member_permissions" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_member_permissions";

CREATE POLICY "l4_adult_update" ON "public"."business_member_permissions" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_members_select_self_owner_or_admin" ON "public"."business_members";

CREATE POLICY "business_members_select_self_owner_or_admin" ON "public"."business_members" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (((user_id = auth.uid()) OR is_business_owner(business_id) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_members_write_owner_or_admin" ON "public"."business_members";

CREATE POLICY "business_members_write_owner_or_admin" ON "public"."business_members" AS PERMISSIVE FOR ALL TO "authenticated"
USING ((is_business_owner(business_id) OR has_permission('admin.review_businesses'::text)))
WITH CHECK ((is_business_owner(business_id) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_members";

CREATE POLICY "l4_adult_delete" ON "public"."business_members" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_members";

CREATE POLICY "l4_adult_insert" ON "public"."business_members" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."business_members";

CREATE POLICY "l4_adult_private_select" ON "public"."business_members" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_members";

CREATE POLICY "l4_adult_update" ON "public"."business_members" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_review_logs_insert_owner_submit_or_admin" ON "public"."business_review_logs";

CREATE POLICY "business_review_logs_insert_owner_submit_or_admin" ON "public"."business_review_logs" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK ((has_permission('admin.review_businesses'::text) OR ((action = 'submitted'::business_review_action) AND (actor_id = auth.uid()) AND is_business_owner(business_id))));

DROP POLICY IF EXISTS "business_review_logs_select_owner_or_admin" ON "public"."business_review_logs";

CREATE POLICY "business_review_logs_select_owner_or_admin" ON "public"."business_review_logs" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((has_permission('admin.review_businesses'::text) OR is_business_owner(business_id)));

DROP POLICY IF EXISTS "business_review_logs_write_admin" ON "public"."business_review_logs";

CREATE POLICY "business_review_logs_write_admin" ON "public"."business_review_logs" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_permission('admin.review_businesses'::text))
WITH CHECK (has_permission('admin.review_businesses'::text));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_review_logs";

CREATE POLICY "l4_adult_delete" ON "public"."business_review_logs" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_review_logs";

CREATE POLICY "l4_adult_insert" ON "public"."business_review_logs" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."business_review_logs";

CREATE POLICY "l4_adult_private_select" ON "public"."business_review_logs" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_review_logs";

CREATE POLICY "l4_adult_update" ON "public"."business_review_logs" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_settings_delete_admin" ON "public"."business_settings";

CREATE POLICY "business_settings_delete_admin" ON "public"."business_settings" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (has_permission('admin.review_businesses'::text));

DROP POLICY IF EXISTS "business_settings_insert_owner_or_admin" ON "public"."business_settings";

CREATE POLICY "business_settings_insert_owner_or_admin" ON "public"."business_settings" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_settings_update_owner_or_admin" ON "public"."business_settings";

CREATE POLICY "business_settings_update_owner_or_admin" ON "public"."business_settings" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_settings";

CREATE POLICY "l4_adult_delete" ON "public"."business_settings" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_settings";

CREATE POLICY "l4_adult_insert" ON "public"."business_settings" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_settings";

CREATE POLICY "l4_adult_update" ON "public"."business_settings" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_settings";

CREATE POLICY "l4_select_private_adult" ON "public"."business_settings" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_settings";

CREATE POLICY "l4_select_public" ON "public"."business_settings" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING ((EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_settings.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now()))))));

DROP POLICY IF EXISTS "business_subscriptions_select_owner_or_admin" ON "public"."business_subscriptions";

CREATE POLICY "business_subscriptions_select_owner_or_admin" ON "public"."business_subscriptions" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((is_business_owner(business_id) OR has_role('admin'::text)));

DROP POLICY IF EXISTS "business_subscriptions_write_admin" ON "public"."business_subscriptions";

CREATE POLICY "business_subscriptions_write_admin" ON "public"."business_subscriptions" AS PERMISSIVE FOR ALL TO "authenticated"
USING (has_role('admin'::text))
WITH CHECK (has_role('admin'::text));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_subscriptions";

CREATE POLICY "l4_adult_delete" ON "public"."business_subscriptions" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_subscriptions";

CREATE POLICY "l4_adult_insert" ON "public"."business_subscriptions" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_private_select" ON "public"."business_subscriptions";

CREATE POLICY "l4_adult_private_select" ON "public"."business_subscriptions" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_subscriptions";

CREATE POLICY "l4_adult_update" ON "public"."business_subscriptions" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "business_tags_delete_owner_or_admin" ON "public"."business_tags";

CREATE POLICY "business_tags_delete_owner_or_admin" ON "public"."business_tags" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "business_tags_insert_owner_or_admin" ON "public"."business_tags";

CREATE POLICY "business_tags_insert_owner_or_admin" ON "public"."business_tags" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK ((((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)) AND (EXISTS ( SELECT 1
   FROM tags t
  WHERE ((t.id = business_tags.tag_id) AND (t.is_active = true) AND (t.is_blocked = false))))));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."business_tags";

CREATE POLICY "l4_adult_delete" ON "public"."business_tags" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."business_tags";

CREATE POLICY "l4_adult_insert" ON "public"."business_tags" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."business_tags";

CREATE POLICY "l4_adult_update" ON "public"."business_tags" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."business_tags";

CREATE POLICY "l4_select_private_adult" ON "public"."business_tags" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."business_tags";

CREATE POLICY "l4_select_public" ON "public"."business_tags" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING ((EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = business_tags.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now()))))));

DROP POLICY IF EXISTS "businesses_insert_registered_user" ON "public"."businesses";

CREATE POLICY "businesses_insert_registered_user" ON "public"."businesses" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((owner_id = auth.uid()) AND has_permission('business.create'::text) AND is_profile_complete(auth.uid())));

DROP POLICY IF EXISTS "businesses_select_owner_or_admin" ON "public"."businesses";

CREATE POLICY "businesses_select_owner_or_admin" ON "public"."businesses" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "businesses_select_public_published" ON "public"."businesses";

CREATE POLICY "businesses_select_public_published" ON "public"."businesses" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((status = 'published'::business_status) AND (is_published = true) AND (is_adult_content = false) AND (show_in_search = true) AND ((expires_at IS NULL) OR (expires_at >= now()))));

DROP POLICY IF EXISTS "businesses_update_admin" ON "public"."businesses";

CREATE POLICY "businesses_update_admin" ON "public"."businesses" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (has_permission('admin.review_businesses'::text))
WITH CHECK (has_permission('admin.review_businesses'::text));

DROP POLICY IF EXISTS "businesses_update_owner" ON "public"."businesses";

CREATE POLICY "businesses_update_owner" ON "public"."businesses" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING ((is_business_owner(id) AND (status <> 'archived'::business_status) AND is_profile_complete(auth.uid())))
WITH CHECK (((owner_id = auth.uid()) AND (status = ANY (ARRAY['draft'::business_status, 'pending_review'::business_status, 'published'::business_status, 'hidden'::business_status, 'rejected'::business_status])) AND is_profile_complete(auth.uid())));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."businesses";

CREATE POLICY "l4_adult_delete" ON "public"."businesses" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."businesses";

CREATE POLICY "l4_adult_insert" ON "public"."businesses" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."businesses";

CREATE POLICY "l4_adult_update" ON "public"."businesses" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "contact_clicks_delete_admin" ON "public"."contact_clicks";

CREATE POLICY "contact_clicks_delete_admin" ON "public"."contact_clicks" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (has_role('admin'::text));

DROP POLICY IF EXISTS "contact_clicks_select_owner_or_admin" ON "public"."contact_clicks";

CREATE POLICY "contact_clicks_select_owner_or_admin" ON "public"."contact_clicks" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((is_business_owner(business_id) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "contact_methods_delete_owner_or_admin" ON "public"."contact_methods";

CREATE POLICY "contact_methods_delete_owner_or_admin" ON "public"."contact_methods" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "contact_methods_insert_owner_or_admin" ON "public"."contact_methods";

CREATE POLICY "contact_methods_insert_owner_or_admin" ON "public"."contact_methods" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "contact_methods_update_owner_or_admin" ON "public"."contact_methods";

CREATE POLICY "contact_methods_update_owner_or_admin" ON "public"."contact_methods" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)))
WITH CHECK (((is_business_owner(business_id) AND is_profile_complete(auth.uid())) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "l4_adult_delete" ON "public"."contact_methods";

CREATE POLICY "l4_adult_delete" ON "public"."contact_methods" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_insert" ON "public"."contact_methods";

CREATE POLICY "l4_adult_insert" ON "public"."contact_methods" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_adult_update" ON "public"."contact_methods";

CREATE POLICY "l4_adult_update" ON "public"."contact_methods" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_select_private_adult" ON "public"."contact_methods";

CREATE POLICY "l4_select_private_adult" ON "public"."contact_methods" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR ( SELECT has_permission('admin.review_businesses'::text) AS has_permission))));

DROP POLICY IF EXISTS "l4_select_public" ON "public"."contact_methods";

CREATE POLICY "l4_select_public" ON "public"."contact_methods" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((is_active IS TRUE) AND (is_approved IS TRUE) AND (EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = contact_methods.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now())))))));

DROP POLICY IF EXISTS "coupon_redemptions_delete_admin" ON "public"."coupon_redemptions";

CREATE POLICY "coupon_redemptions_delete_admin" ON "public"."coupon_redemptions" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (has_permission('admin.manage_home_content'::text));

DROP POLICY IF EXISTS "coupon_redemptions_select_self_owner_or_admin" ON "public"."coupon_redemptions";

CREATE POLICY "coupon_redemptions_select_self_owner_or_admin" ON "public"."coupon_redemptions" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (((user_id = auth.uid()) OR (( SELECT is_current_user_adult() AS is_current_user_adult) AND ((EXISTS ( SELECT 1
   FROM coupons c
  WHERE ((c.id = coupon_redemptions.coupon_id) AND is_business_owner(c.business_id)))) OR has_permission('admin.manage_home_content'::text)))));

DROP POLICY IF EXISTS "coupons_write_owner_or_admin" ON "public"."coupons";

CREATE POLICY "coupons_write_owner_or_admin" ON "public"."coupons" AS PERMISSIVE FOR ALL TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR has_permission('admin.manage_home_content'::text))))
WITH CHECK ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR has_permission('admin.manage_home_content'::text))));

DROP POLICY IF EXISTS "l4_coupon_adult_delete" ON "public"."coupons";

CREATE POLICY "l4_coupon_adult_delete" ON "public"."coupons" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_coupon_adult_insert" ON "public"."coupons";

CREATE POLICY "l4_coupon_adult_insert" ON "public"."coupons" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_coupon_adult_update" ON "public"."coupons";

CREATE POLICY "l4_coupon_adult_update" ON "public"."coupons" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (( SELECT is_current_user_adult() AS is_current_user_adult))
WITH CHECK (( SELECT is_current_user_adult() AS is_current_user_adult));

DROP POLICY IF EXISTS "l4_coupons_select_private" ON "public"."coupons";

CREATE POLICY "l4_coupons_select_private" ON "public"."coupons" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((( SELECT is_current_user_adult() AS is_current_user_adult) AND (is_business_owner(business_id) OR has_permission('admin.manage_home_content'::text))));

DROP POLICY IF EXISTS "l4_coupons_select_public" ON "public"."coupons";

CREATE POLICY "l4_coupons_select_public" ON "public"."coupons" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
USING (((status = 'active'::coupon_status) AND ((starts_at IS NULL) OR (starts_at <= now())) AND ((ends_at IS NULL) OR (ends_at >= now())) AND (EXISTS ( SELECT 1
   FROM businesses b
  WHERE ((b.id = coupons.business_id) AND (b.status = 'published'::business_status) AND (b.is_published IS TRUE) AND (b.is_adult_content IS FALSE) AND (b.show_in_search IS TRUE) AND ((b.expires_at IS NULL) OR (b.expires_at >= now())))))));

DROP POLICY IF EXISTS "page_views_delete_admin" ON "public"."page_views";

CREATE POLICY "page_views_delete_admin" ON "public"."page_views" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (has_role('admin'::text));

DROP POLICY IF EXISTS "page_views_select_owner_or_admin" ON "public"."page_views";

CREATE POLICY "page_views_select_owner_or_admin" ON "public"."page_views" AS PERMISSIVE FOR SELECT TO "authenticated"
USING ((is_business_owner(business_id) OR has_permission('admin.review_businesses'::text)));

DROP POLICY IF EXISTS "ad_assets_owner_delete" ON "storage"."objects";

CREATE POLICY "ad_assets_owner_delete" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((bucket_id = 'ad-assets'::text) AND is_owned_business_folder((storage.foldername(name))[1]) AND (NOT (EXISTS ( SELECT 1
   FROM ad_assets a
  WHERE ((a.storage_bucket = 'ad-assets'::text) AND (a.storage_path = objects.name)))))));

DROP POLICY IF EXISTS "ad_assets_owner_insert" ON "storage"."objects";

CREATE POLICY "ad_assets_owner_insert" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((bucket_id = 'ad-assets'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "ad_assets_owner_select" ON "storage"."objects";

CREATE POLICY "ad_assets_owner_select" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (((bucket_id = 'ad-assets'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "business_media_owner_delete" ON "storage"."objects";

CREATE POLICY "business_media_owner_delete" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated"
USING (((bucket_id = 'business-media'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "business_media_owner_insert" ON "storage"."objects";

CREATE POLICY "business_media_owner_insert" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated"
WITH CHECK (((bucket_id = 'business-media'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "business_media_owner_select" ON "storage"."objects";

CREATE POLICY "business_media_owner_select" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
USING (((bucket_id = 'business-media'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "business_media_owner_update" ON "storage"."objects";

CREATE POLICY "business_media_owner_update" ON "storage"."objects" AS PERMISSIVE FOR UPDATE TO "authenticated"
USING (((bucket_id = 'business-media'::text) AND is_owned_business_folder((storage.foldername(name))[1])))
WITH CHECK (((bucket_id = 'business-media'::text) AND is_owned_business_folder((storage.foldername(name))[1])));

DROP POLICY IF EXISTS "l4_commercial_storage_adult_delete" ON "storage"."objects";

CREATE POLICY "l4_commercial_storage_adult_delete" ON "storage"."objects" AS RESTRICTIVE FOR DELETE TO "authenticated"
USING (
CASE
    WHEN (bucket_id = ANY (ARRAY['business-media'::text, 'ad-assets'::text])) THEN ( SELECT is_current_user_adult() AS is_current_user_adult)
    ELSE true
END);

DROP POLICY IF EXISTS "l4_commercial_storage_adult_insert" ON "storage"."objects";

CREATE POLICY "l4_commercial_storage_adult_insert" ON "storage"."objects" AS RESTRICTIVE FOR INSERT TO "authenticated"
WITH CHECK (
CASE
    WHEN (bucket_id = ANY (ARRAY['business-media'::text, 'ad-assets'::text])) THEN ( SELECT is_current_user_adult() AS is_current_user_adult)
    ELSE true
END);

DROP POLICY IF EXISTS "l4_commercial_storage_adult_select" ON "storage"."objects";

CREATE POLICY "l4_commercial_storage_adult_select" ON "storage"."objects" AS RESTRICTIVE FOR SELECT TO "authenticated"
USING (
CASE
    WHEN (bucket_id = 'ad-assets'::text) THEN ( SELECT is_current_user_adult() AS is_current_user_adult)
    ELSE true
END);

DROP POLICY IF EXISTS "l4_commercial_storage_adult_update" ON "storage"."objects";

CREATE POLICY "l4_commercial_storage_adult_update" ON "storage"."objects" AS RESTRICTIVE FOR UPDATE TO "authenticated"
USING (
CASE
    WHEN (bucket_id = ANY (ARRAY['business-media'::text, 'ad-assets'::text])) THEN ( SELECT is_current_user_adult() AS is_current_user_adult)
    ELSE true
END)
WITH CHECK (
CASE
    WHEN (bucket_id = ANY (ARRAY['business-media'::text, 'ad-assets'::text])) THEN ( SELECT is_current_user_adult() AS is_current_user_adult)
    ELSE true
END);

COMMIT;
