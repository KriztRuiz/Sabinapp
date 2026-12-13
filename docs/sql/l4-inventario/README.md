# Inventario L4 — revisión 2
57 funciones únicas, 21 restricciones, 27 ACL de tablas y 141 políticas. La definición corregida de business_has_minimum_review_data sustituye la anterior. Los JSON preservan los metadatos exportados. El SQL de funciones y políticas es candidato, no migración probada. Requiere esquema base compatible, tabla de aceptaciones, tipos, roles, triggers y dependencias existentes. No ejecutar todavía. Los permisos de tablas son una captura histórica, no aplicar como política final. La revocación definitiva sigue pendiente. No incluye datos de usuarios. No se ha verificado ejecución PostgreSQL ni restauración.

## Actualizacion del 12 de diciembre de 2026

La restriccion definitiva de public.businesses fue
aplicada y verificada en Supabase Beta.

- anon: 19 columnas de lectura, sin escritura directa.
- authenticated: 19 columnas de lectura, sin escritura directa.
- service_role: permisos completos conservados.
- RPC privadas: acceso autenticado sujeto a autorizacion interna.

Migracion correspondiente:

../sabinapp-privacidad-permisos-businesses-l4.sql

El archivo permisos-tablas.json conserva la captura
historica anterior a esta restriccion.

Las pruebas funcionales y de restauracion siguen pendientes.
