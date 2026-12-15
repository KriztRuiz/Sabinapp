# L4.6.7I - Consolidacion E.4.7, E.4.8, E.5 e I.3F

Fecha de verificacion: 2026-12-14, America/Monterrey.
Rama de trabajo: beta. No se da por certificado el entorno de produccion.

## Cambios implementados
- E.4.7: elegibilidad central de negocios, anunciantes, portada, ubicaciones, destinos, activos y eventos publicitarios. El cliente descarta destinos inseguros y activos publicos sin ruta privada firmada. Los archivos SQL de referencia de 12 funciones estan en docs/sql/l4-inventario/funciones-elegibilidad-e47-verificadas.sql.
- E.4.8: clasificacion editorial general/sensitive/restricted/unclassified; sugerencia IA no vinculante; aviso generico; RPC de publicacion con clasificacion explicita. Cinco scripts SQL en docs/sql/sabinapp-news-classification-l4-*.sql, en orden stage1, backfill, eligibility, publish, ai. El backfill es especifico de los datos beta, no se debe aplicar ciegamente en produccion.
- I.3F: operaciones de escritura, lectura publica, reportes propios, moderacion y bitacoras por RPC. Eliminados los accesos directos desde app, lib y components a reviews, news_comments, reports y get_public_profile_labels. Las respuestas publicas de autores contienen alias e is_mine, no UUID de autor. Los administradores autorizados reciben las identidades necesarias para moderar.
- Funciones comunitarias y ACL verificadas: docs/sql/l4-inventario/funciones-comunidad-l4-verificadas.sql. Estas instantaneas requieren tablas/tipos/dependencias preexistentes; no constituyen un respaldo completo ni una migracion inicial.
- I.3G: SQL preparado en docs/sql/sabinapp-privacidad-permisos-comunidad-l4.sql. NO aplicar hasta confirmar despliegue de I.3F en beta.
- Cuatro funciones con search_path mutable corregidas con migracion l4_fix_four_function_search_paths y documentadas en docs/sql/sabinapp-l4-search-path-hardening.sql. Las tres pruebas de slugify (normal, nulo, acentos) pasaron.

## Evidencia de pruebas
- E.4.7: 12 funciones y 18 integraciones verificadas; 26 casos de URL segura en TS. 14 negocios, 8 elegibles; 14 campañas, 0 activas; 18 activos (11 activos con archivo). Los datos actuales no permiten certificar entregas de campañas activas.
- E.4.8: 13 noticias, 10 elegibles, 14 candidatos, 3 comentarios, 0 discrepancias entre clasificacion de candidato publicado y noticia. Prueba transaccional de cuatro clases, visibilidad anon correcta y rollback.
- E.5: 55 politicas RESTRICTIVE; siete casos de edad (menor de 13, 13, 17, 18, 120, 121, futuro) correctos. Prueba adicional con perfiles sinteticos de 13 y 18, rol registered_user, sesion SQL authenticated, exitos: permisos comunitarios, negocio.create solo adulto, ausencia de permisos administrativos, guardar resena/comentario, cooldown 8h y 30s, is_mine propio y ajeno, rechazo de autorreporte, dos reportes validos, rechazo duplicado, aislamiento de consulta privada. Script reproducible: docs/sql/l4-inventario/prueba-transaccional-comunidad-e5-f10.sql. Se verifico rollback: 3 perfiles, 3 resenas, 3 comentarios, 3 reportes, 0 registros sinteticos persistentes.
- Lectura publica anon de RPC: 8 negocios elegibles, 3 resenas, 10 noticias, 0 comentarios visibles con datos actuales; 0 propios en ambas RPC; IDs inexistentes sin filas.
- 11 RPC comunitarias inspeccionadas: propietario postgres, SECURITY DEFINER, search_path fijado, solo dos publicas anon; otras autenticadas con validaciones internas.
- No hay vistas ni politicas externas detectadas que consulten directamente las tres tablas comunitarias. El catalogo no tiene ACL de columna explicitas en estas tablas.
- npm run lint y npm run build verificados con Next.js 16.4.6, 30/30 paginas incluyendo el ajuste final de formularios. Codigo de salida 0.

## Pendientes y limites
- La RPC anterior de publicacion de noticias no tiene EXECUTE para la app; la beta anterior requiere actualizarse. No revocar acceso directo a tablas hasta verificar la nueva version desplegada.
- La prueba de asignacion de rol privilegiado a adolescente fue bloqueada por el conector; no se intento eludir. Validar en entorno autorizado. Tampoco se ha validado todo el ciclo de moderacion administrativa, concurrencia, perfiles suspendidos e incompletos con UI real.
- Los perfiles de prueba se crean dentro de transacciones reversibles. No se ha comprobado que las cuentas reales posean identidad/edad verificada externamente.
- Advertencia editorial generica; no hay seleccion de categorias especificas ni persistencia del motivo de clasificacion restricted al rechazar. Sugerencia IA no automatiza publicacion.
- Limites publicidad: regex SQL y parser URL TS no equivalentes, tel estricto, URLs antiguas firmadas pueden seguir vigentes; sin prueba de campaña activa y concurrencia; URLs de portada sin entidad moderada aun requieren revision.
- Sin paginacion en RPC de comentarios/resenas; en historiales la interfaz muestra hasta 50 registros. Ajustar antes de escalar.
- Security Advisor: 0 avisos search_path mutable tras correccion; quedan 4 tablas internas sin politicas (RLS sin acceso directo intencional), 12 advertencias anon y 48 authenticated SECURITY DEFINER (requieren revision caso por caso), 1 advertencia proteccion de contrasenas filtradas. No equivale a certificacion de seguridad.
- Las pruebas manuales integrales permanecen reservadas para el cierre acordado.
