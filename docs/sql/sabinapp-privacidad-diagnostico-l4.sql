-- Sabinapp: diagnostico de privacidad. Solo metadatos; ejecutar en SQL Editor.
BEGIN READ ONLY;

-- 1. Inventario de columnas y tipos.
SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY table_name, ordinal_position;

-- 2. Condiciones de RLS.
SELECT schemaname, tablename, policyname, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname IN ('public', 'storage')
ORDER BY schemaname, tablename, policyname;

-- 3. Privilegios efectivos de tablas (incluye herencia).
SELECT c.relname AS tabla, r.rolname AS rol,
       has_table_privilege(r.oid,c.oid,'SELECT') AS puede_select,
       has_table_privilege(r.oid,c.oid,'INSERT') AS puede_insert,
       has_table_privilege(r.oid,c.oid,'UPDATE') AS puede_update,
       has_table_privilege(r.oid,c.oid,'DELETE') AS puede_delete
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
CROSS JOIN pg_roles r
WHERE n.nspname = 'public' AND c.relkind IN ('r','p','v','m')
AND r.rolname IN ('anon','authenticated')
ORDER BY c.relname,r.rolname;

-- 4. Funciones públicas y capacidad de ejecución; sin leer cuerpos.
SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS auth_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.prokind IN ('f','p')
ORDER BY p.proname, argumentos;

-- 5. Buckets (sin listar objetos).
SELECT id, public, file_size_limit, allowed_mime_types
FROM storage.buckets ORDER BY id;

-- 6. Existencia de extension de tareas programadas.
SELECT extname, extversion FROM pg_extension WHERE extname = 'pg_cron';

ROLLBACK;
