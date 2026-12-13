# Complemento estructural L4

Captura de Beta: 86 columnas de siete tablas publicas, 25 indices, 20 triggers (incluye auth.users), 24 enums.

- estructura-l4.json: metadatos completos.
- triggers-referencia.sql: definiciones de referencia, no migracion ejecutable sobre tablas existentes.
- guard-profile-identity-fields-verificado.sql: definicion contrastada con Beta.

## Orden propuesto para ensayo en una base aislada
1. Restaurar esquema base compatible y roles propios de Supabase.
2. Verificar tipos, columnas, restricciones y dependencias. Crear/actualizar aceptaciones con seis columnas y sus restricciones e indices.
3. Instalar funciones vigentes y ACL verificadas (incluyendo dependencias externas al inventario). Resolver cambios de retorno sin CASCADE.
4. Instalar triggers y politicas RLS revisados; conservar los triggers gestionados por Supabase.
5. Aplicar permisos definitivos de businesses al final, usando sabinapp-privacidad-permisos-businesses-l4.sql. No restaurar ACL historicas.
6. Comparar catalogos y realizar pruebas de aislamiento y restauracion.

No es un respaldo completo ni una migracion certificada. No ejecutar SQL de referencia. No incluye datos de usuarios. Faltan verificar funciones ajenas a las 57, restricciones de otras tablas, dependencias y ejecucion en una base aislada.

## Verificacion de la funcion de identidad

La definicion de guard_profile_identity_fields()
coincide con la exportacion vigente de Beta.

Permisos finales verificados:
- PUBLIC: revocado.
- anon: sin ejecucion.
- authenticated: sin ejecucion.
- service_role: ejecucion permitida.
- postgres: ejecucion permitida.
- Trigger de identidad: habilitado.

Migracion correspondiente:
../../sabinapp-privacidad-permisos-identidad-l4.sql

Total de funciones inventariadas: 58.
La restauracion en una base aislada sigue pendiente.
