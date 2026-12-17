# L4.10 - Retencion de datos y preparacion de supresion (propuesta)

Fecha local: 2026-12-16. Rama beta. No constituye aprobacion de plazos ni certificacion legal.

## Decision del fundador: canal de privacidad
Se aprueba un correo dedicado exclusivamente a privacidad y derechos ARCO. El fundador aun no dispone de correo de Sabinapp. La direccion definitiva se asignara al configurar el dominio. privacidad@sabinapp.mx es solo un ejemplo, no un buzon operativo. No publicar mailto, no usar correo personal por defecto, no presentar el canal externo como disponible. Antes de produccion, verificar recepcion, respuesta, acceso restringido y procedimiento de contingencia para personas sin cuenta, sin acceso y representantes acreditados.

## Inventario real
- Version de Render comprobada por /api/version: f8af9f0, HTTP 200. Coincide con GitHub. El primer intento agoto el tiempo; el segundo respondio.
- search_logs, page_views, contact_clicks, ad_event_rate_counters, guardian_link_invites y business_notice_acceptances no consumidas: 0 filas cada una.
- Publicidad: 108 impresiones (102 de activo y 6 apariciones), 12 clics; 82 impresiones de activo y 6 clics tienen mas de 90 dias. Los 88 pertenecen a campanas archivadas. No se borraron.
- 3 perfiles, 14 negocios, 14 campanas, 5 pagos, 40 cambios de negocio, 12 bitacoras de revision de negocio, 4 cambios de rol, 3 reportes, 3 resenas y 3 comentarios. Sin solicitudes ARCO, recibos versionados ni solicitudes de representante.
- Cron ya existente: sabinapp-cleanup-ad-rate-counters, 0 3 * * *, elimina contadores de mas de 48 horas; 10/10 ultimas ejecuciones exitosas. Mantener sin cambios.
- Diagnostico SQL reproducible de solo lectura: docs/sql/sabinapp-l410-retention-dry-run.sql. Los umbrales se muestran como simulacion y NO autorizan supresion.

## Matriz propuesta (requiere aprobacion)
| Datos | Plazo propuesto | Accion prevista / condicion |
|---|---|---|
| Busquedas individuales | 30 dias desde evento | Minimizar texto y eliminar identificadores/eventos cuando no exista finalidad ni bloqueo |
| Visitas, clics de contacto y publicidad individuales | 90 dias desde evento | Agregar y conciliar antes de eliminar; conservar excepciones por reclamaciones, fraude o contrato |
| Contadores antifraude de anuncios | 48 horas | Mantener limpieza existente; verificar necesidad y ventana de rate limit |
| Invitaciones de representante expiradas o invalidadas | 7 dias despues de la ultima de expiracion/invalidation | Eliminar hash y vinculo temporal una vez concluido enfriamiento; no eliminar autorizaciones ni solicitudes |
| Aceptaciones de aviso de negocio no consumidas | 30 dias desde aceptacion | Limpiar solo las no consumidas y vencidas, confirmar que no son evidencia de una operacion |
| Auditoria administrativa ordinaria | 12 meses desde evento | Revisar necesidad; reducir campos identificativos cuando sea viable |
| Moderacion, reclamaciones o incidentes cerrados | 24 meses desde cierre, sujeto a evaluacion | Minimizar despues de cierre; conservar mientras haya disputa u obligacion |
| Agregados estadisticos | Mientras subsista finalidad demostrable | Totales sin session_key, viewer_id, consultas, referrer ni user_agent; restringir granularidad y evitar reidentificacion; revisar anualmente |
| Identidad y cuenta, vinculacion de menores, ARCO, recibos legales y pagos | Plazo individual segun finalidad, bloqueo y obligaciones | No aplicar purga generica. Resolver con asesoria y matriz de dependencias |
| Archivos y respaldos | Pendiente de verificar proveedor y obligaciones | No eliminar directamente storage.objects; usar API autorizada tras verificar referencias y retencion |

Los 30/90 dias y 12/24 meses son propuestas operativas, no plazos legales universales. No se aprueban ni activan por este documento. No usar una retencion ilimitada por defecto.

## Dependencias criticas comprobadas
get_admin_ad_metrics cuenta filas originales. get_owner_ad_metrics_v2 distingue appearance/asset y cuenta por activo; get_owner_ad_metrics legacy tambien consulta eventos. resubmit_interstitial_ad_request_storage impide reenviar campanas con eventos previos. register_public_ad_event deduplica por sesion y ventana temporal. Por tanto una purga directa puede reducir metricas o reabrir una campana que ya tuvo actividad. Se requiere conservar totales historicos y una marca de actividad previa, revisar todos los consumidores y conservar definiciones existentes. No confundir impresiones de activo con apariciones.
Las FK revelan que borrar auth.users puede borrar negocios, resenas, comentarios y aceptaciones; borrar perfiles puede borrar recibos legales y vinculaciones; borrar negocios puede borrar reportes, bitacoras y contenido; borrar campanas puede borrar pagos. Otros SET NULL conservan textos e instantaneas que pueden seguir identificando personas. No habilitar borrado de cuenta sin plan de bloqueo, minimizacion, preservacion de obligaciones, archivos y revocacion de sesiones. Las copias antiguas requieren politica de restauracion que reaplique supresiones verificadas.

## Secuencia de implementacion propuesta
1. Aprobar plazos operativos y excepciones. Revisar plazos legales de cada evidencia y pagos por separado.
2. Disenar agregados por campana/activo y tipo sin identificadores de visitantes; conciliacion exacta antes/despues, incluyendo guardia de actividad previa. No usar datos agregados con granularidad que permita inferir una persona.
3. Prueba reversible, datos sinteticos autorizados, locks/idempotencia, exclusiones de campanas en disputa o no cerradas, no perdida de metricas, prueba de restauracion. Mantener logs de ejecucion sin datos personales.
4. Solo tras validacion, activar por separado la purga controlada, acotada y reversible mediante respaldo verificado. Revisar resultados y fallos; nunca purgar por edad solamente cuando exista obligacion de conservar.
5. Tramitar cancelacion y cierre individual mediante flujo ARCO, verificar identidad y facultades, bloquear, conservar evidencias necesarias y ejecutar supresion/anonimizacion de forma documentada. No borrar automaticamente al recibir solicitud.

## Decision posterior del fundador - 2026-12-16 (prevalece sobre propuestas anteriores)

Maximizar la conservacion licita y comercialmente util. La matriz inicial se conserva como antecedente de diseno, no como calendario de purga aprobado. La retencion indefinida se aplica a archivos y estadisticas realmente anonimos y a informacion no personal que pueda conservarse licitamente; los datos personales se conservan mientras exista finalidad especifica, necesidad y base juridica aplicable, y posteriormente durante los plazos de bloqueo/conservacion que correspondan. El consentimiento no elimina los principios de finalidad y proporcionalidad. Los datos ilegales o irrelevantes no se incorporan a productos estadisticos; se tramita su retiro, bloqueo o supresion segun corresponda, sin destruir evidencia que deba conservarse por obligacion o incidente.

Para eventos individuales, 30/90 dias permanecen como ventanas tecnicas propuestas y revisables, no autorizacion de borrado. Se prioriza extraer metricas utiles sin identidades antes de cualquier supresion. Los agregados vinculados a una cuenta, negocio de persona fisica, o combinaciones que permitan identificar individuos siguen sujetos a proteccion de datos; sustituir UUID por hash no basta para anonimizar.

Se incluye a adolescentes en el futuro resumen personal voluntario bajo condiciones de autorizacion especifica del representante acreditado, asentimiento, privacidad por defecto, revocacion, minimizacion y revision legal. Se mantiene prohibicion de publicidad personalizada a menores. No se habilitan nuevos tratamientos hoy. Ver especificacion SABINAPP-L410-ESTADISTICAS-HISTORICAS.md.
