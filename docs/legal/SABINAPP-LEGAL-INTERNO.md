# Sabinapp 1.0 — Cumplimiento legal dentro del proyecto

**Actualización:** 2026-12-03 | **Estado:** planificación, no implementado ni auditado en vivo.

## 1. Alcance

Persona física, fundador único; directorio moderado, landings, publicidad, noticias, clima, métricas y contenido comunitario según funcionalidades efectivamente habilitadas. No intermediar compraventas ni custodiar fondos de terceros. Renovación manual propuesta; no activar cobro recurrente, cuentas de menores o publicidad política sin nueva evaluación. Los límites son propuestas de producto, no prohibiciones universales. La contabilidad queda fuera de esta hoja.

Base normativa a revisar en versiones vigentes: LFPDPPP (nueva ley DOF 20/03/2025 y reformas), LFPC, LFDA, LFPPI, Código de Comercio, Código Civil de Nuevo León y disposiciones específicas de publicidad. Fuente general: https://www.diputados.gob.mx/LeyesBiblio/ ; https://www.nl.gob.mx/. No todo documento separado es legalmente obligatorio: importa el contenido y la función efectiva.

## 2. Documentos públicos

| ID | Documento | Contenido mínimo por validar | Prioridad |
|---|---|---|---|
| I-01 | Aviso de privacidad integral y simplificado | Identidad/domicilio del responsable, datos, finalidades, transferencias, mecanismos ARCO, limitación/revocación, cambios, contacto; avisos por contexto | P0 |
| I-02 | Términos y condiciones | Alcance, cuentas, elegibilidad, roles, obligaciones, licencias limitadas, suspensión, reclamaciones, responsabilidad sin excluir derechos irrenunciables | P0 |
| I-03 | Política de publicación | Titularidad/autorización, exactitud, imágenes, categorías reguladas, moderación, correcciones y retiro | P0 |
| I-04 | Normas comunitarias | Conductas prohibidas, reportes, revisión, sanciones y reclamaciones; solo activar comentarios con controles | P0 si habilitados |
| I-05 | Política comercial y publicitaria | Precio total, impuestos aplicables, duración, activación, revisión, pagos, cancelaciones/devoluciones, soporte y condiciones específicas de campaña | P0 antes de cobros |
| I-06 | Política editorial | Fuentes, licencias, resúmenes propios, IA, fechas, correcciones, retiro y revisión humana según riesgo | P0 si noticias activas |
| I-07 | Cookies y tecnologías de seguimiento | Inventario real de cookies/localStorage, finalidad, duración, terceros, controles y consentimiento cuando aplique; integrar al aviso si suficiente | P0 |

## 3. Interfaces y rutas

Rutas comprobables en el archivo histórico `SABINAPP-SOURCES-UPDATE(1).md`: `app/layout.tsx`, `app/auth/sign-up/page.tsx`, `app/auth/actions.ts`, `app/dashboard/negocios/page.tsx`, `app/dashboard/negocios/[businessId]/edit/page.tsx`, `app/dashboard/negocios/[businessId]/edit/actions.ts`, `app/negocio/[slug]/page.tsx`, `components/landing/public-business-landing.tsx`, `components/landing/contact-hub.tsx`. El archivo no demuestra el estado actual del repositorio. Verificar antes de editar.

| ID | Superficie | Cambio propuesto | Criterio de aceptación |
|---|---|---|---|
| I-08 | Footer y centro legal | Enlaces públicos, accesibles sin login; rutas propuestas `/legal` y subrutas | Documentos navegables, responsive y versionados |
| I-09 | Registro y autenticación | Aviso contextual, aceptación expresa de términos, consentimientos separados cuando proceda; no usar casillas preseleccionadas | Registro funciona y servidor conserva evidencia |
| I-10 | Perfil | Contacto privacidad, solicitud ARCO, revocación y cierre de cuenta | Identidad verificada proporcionalmente; seguimiento y plazos |
| I-11 | Alta/edición de negocio | Declaración de autorización y derechos sobre contenido; aviso de qué datos serán públicos | Validación servidor; evidencia y moderación |
| I-12 | Landing/directorio | Canal para denunciar suplantación, errores y derechos de terceros; distinguir verificación de garantía | Reporte probado sin exponer datos privados |
| I-13 | Planes/campañas | Resumen previo a contratación, precio final, periodo, condiciones y aceptación; anuncios identificados | Evidencia de operación; cancelación/reclamación funcional |
| I-14 | Noticias y comentarios | Fuente, fecha, corrección, reporte, moderación; revisar licencias antes de publicar | Retiro/corrección verificables; no copiar contenido no autorizado |
| I-15 | Admin | Cola de reportes, registro de decisión, motivos, acceso restringido y trazabilidad | Pruebas de roles y aislamiento |

## 4. Datos, permisos y seguridad (Supabase)

- [ ] I-16 P0: inventariar tablas, columnas, buckets, logs, datos públicos/privados, finalidades, destinatarios, retención y base de tratamiento. No asumir esquema a partir de versiones anteriores.
- [ ] I-17 P0: diseñar registro de documentos legales (versión, fecha efectiva, contenido inmutable/hash) y aceptación (usuario, versión, fecha servidor, contexto); separar consentimiento opcional. No recopilar IP por defecto sin necesidad justificada.
- [ ] I-18 P0: RLS y permisos de lectura/escritura de documentos, aceptación, solicitudes ARCO y reportes; impedir alteración de evidencias por clientes; evitar secretos o service role en navegador.
- [ ] I-19 P0: diseñar proceso ARCO con verificación proporcional, respuesta y ejecución dentro de plazos legales, registro privado y excepciones fundamentadas. La cancelación puede requerir bloqueo y supresión posterior; archivar no equivale a eliminar.
- [ ] I-20 P0: definir retención, eliminación/anónimización y tratamiento de backups, storage, logs, métricas y cuentas; conservar únicamente datos necesarios o exigidos.
- [ ] I-21 P0: procedimiento de incidentes, contención, preservación de evidencias, notificación a afectados cuando proceda y remediación.
- [ ] I-22 P0: revisar transferencias/encargados e impedir enviar datos innecesarios a servicios IA y externos.
- [ ] I-23 P0: pruebas anon/auth/dueño/subadmin/admin, acceso directo a API, RLS, storage y aislamiento entre negocios; no usar datos reales en beta.

No se incluye SQL todavía porque el esquema real no se ha inspeccionado. Cada migración futura deberá traer SQL completo para SQL Editor, precondiciones, verificación y estrategia de reversión. Separar datos, permisos, interfaces y estilos.

## 5. Propiedad intelectual y documentación interna

- [ ] I-24 P1: verificar si existen `LICENSE`, `COPYRIGHT.md`, `THIRD-PARTY-NOTICES.md`; preparar licencia del código propio sin alterar licencias de terceros.
- [ ] I-25 P1: inventario de aportaciones humanas, IA, dependencias, imágenes, iconos y fuentes; registrar procedencia y obligaciones, no afirmar autoría exclusiva sobre todo resultado de IA.
- [ ] I-26 P1: confirmar repositorio privado y control de activos; no almacenar credenciales, identificaciones ni expedientes privados en Git.
- [ ] I-27 P0: retirar contenido ficticio de producción y revisar uso de marcas ajenas; no mostrar ® para Sabinapp antes del registro concedido.

## 6. Implementación por fases

1. L3/L4: confirmar obligaciones externas, inventario real de datos y proveedores; decidir alcance y funcionalidades activas.
2. L5–L8: redactar y revisar políticas y condiciones específicas con el fundador; no publicar borradores con datos inventados.
3. L9: implementar rutas, componentes, registro de aceptación, solicitudes y moderación según esquema validado.
4. L10: probar flujos, accesibilidad, seguridad, vigencia documental y evidencias; no lanzar funcionalidades con pendientes P0 relevantes.

Comandos de diagnóstico (Git Bash, desde repositorio real):

```bash
git status --short
find app components lib docs -type f | sort
git grep -inE 'privacy|privacidad|terms|terminos|cookies|consent|legal|arco' -- app components lib docs || true
```

Después de cada fase de cambios:

```bash
npm run lint
npm run build
```

No se ha modificado código ni base de datos en esta entrega; lint/build pendientes hasta implementar. Rutas nuevas son propuestas, no existentes confirmadas. Evitar `npm audit fix --force`.

## 7. Criterios de salida y bitácora

- [ ] Documentos vigentes, identidad real y canales operativos.
- [ ] Evidencias de aceptación y consentimiento accesibles solo a roles autorizados.
- [ ] Moderación, denuncias, solicitudes de privacidad y reclamaciones probadas.
- [ ] Contratación transparente y licencias/proveedores revisados.
- [ ] Pruebas funcionales y de seguridad con lint/build exitosos.
- [ ] Pendientes P0 resueltos o funcionalidad desactivada; revisión profesional puntual si el riesgo lo exige.

| Fecha | ID | Resultado | Evidencia | Pendiente |
|---|---|---|---|---|
| 2026-12-03 | General | Hoja de ruta creada | Este archivo | Auditar código y datos reales |

Complementos: `SABINAPP-LEGAL-PRESENCIAL.md`, `SABINAPP-LEGAL-EXTERNO-ONLINE.md`. No constituye certificación de cumplimiento.

## Actualización 2026-12-04 — L2.5

I-24: creados `LICENSE`, `COPYRIGHT.md` y `THIRD-PARTY-NOTICES.md` como documentación inicial; avisos completos pendientes. I-25: inventario parcial en `SABINAPP-PROPIEDAD-INTELECTUAL.md` y `SABINAPP-LICENCIAS-TERCEROS.md`. I-26 e I-27 pendientes. No se modifica lógica, interfaz ni base de datos en L2.5. No publicar estos documentos internos como políticas de usuario sin revisión.

## Actualización 2026-12-04 — L4.1/L4.2

I-16: inventario estructural real de 46 tablas, RLS habilitado en todas, dos buckets; tratamiento efectivo y permisos detallados pendientes. Evidencia en `SABINAPP-INVENTARIO-DATOS-PERSONALES.md`. Consulta de diagnóstico no destructiva en `../sql/sabinapp-privacidad-diagnostico-l4.sql`, aún no ejecutada en esta fase. I-17 a I-23 pendientes. Edad mínima real 13 años, sexo obligatorio; cambios sujetos a decisión expresa y revisión de dependencias. No se modificó Supabase.

## Decisión del fundador — 2026-12-06

Edad mínima 13 años con protección reforzada; sexo opcional; nacimiento completo y nombre completo obligatorios; teléfono opcional; métricas individuales limitadas y agregadas. Sustituye propuestas previas incompatibles. Véase `SABINAPP-DECISIONES-PRIVACIDAD.md` para requisitos P0 y secuencia. No activar registro público de adolescentes hasta validar protecciones. Sin cambios de esquema ni borrados en esta fase.

## Actualización 2026-12-06 — L4.4/L4.5

Diagnóstico aportado: profiles.sex admite NULL y CHECK admite valores válidos; completitud exigía sexo en sync_profile_is_adult_verified y handle_new_auth_user. Migración preparada en ../sql/sabinapp-privacidad-sexo-opcional-l4.sql; ejecución en beta pendiente de confirmar. Cambios locales en registro, edición de perfil y tres comprobaciones de completitud; no desplegar hasta validar SQL y pruebas funcionales. Sin cambios a RLS ni registros existentes. Cron activo 03:00 UTC, diez últimas ejecuciones exitosas. Protección de fecha de nacimiento y transición a mayoría de edad pendientes en L4.6.
