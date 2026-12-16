-- Apply only after beta deployment uses price RPCs.
BEGIN;
REVOKE SELECT ON TABLE public.business_items FROM PUBLIC, anon, authenticated;
REVOKE SELECT (price) ON TABLE public.business_items FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,business_id,type,name,description,currency,image_url,is_active,is_featured,sort_order,created_at,updated_at,show_price,image_alt,image_storage_bucket,image_storage_path) ON TABLE public.business_items TO anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.business_items FROM PUBLIC, anon;
DO $verify$
DECLARE v_role text;
BEGIN
 FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
  IF has_column_privilege(v_role,'public.business_items','price','SELECT')
     OR NOT has_column_privilege(v_role,'public.business_items','id','SELECT')
     OR NOT has_function_privilege(v_role,'public.get_public_business_item_prices(uuid[])','EXECUTE') THEN
    RAISE EXCEPTION 'Invalid item price ACL: %',v_role;
  END IF;
 END LOOP;
 IF has_function_privilege('anon','public.get_private_business_item_prices(uuid[])','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.get_private_business_item_prices(uuid[])','EXECUTE')
    OR NOT has_column_privilege('authenticated','public.business_items','price','UPDATE')
    OR NOT has_column_privilege('authenticated','public.business_items','price','INSERT') THEN
   RAISE EXCEPTION 'Invalid private price ACL';
 END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
