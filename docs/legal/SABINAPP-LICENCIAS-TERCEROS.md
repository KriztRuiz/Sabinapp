# Sabinapp — auditoría de licencias de terceros

Fecha: 2026-12-04. Base: commit 1271801; inspección local Windows, package-lock.json y node_modules. No certifica el despliegue Linux.

## Evidencia
446 entradas del lockfile; 372 presentes localmente; 354 con archivo de licencia/aviso en raíz, 18 sin archivo identificado por nombre, 74 ausentes. No confundir ausencia de archivo con ausencia de licencia. Revisar divergencias de plataforma.

Paquetes a revisar: @humanfs/types, @napi-rs/wasm-runtime, @next/env, @next/eslint-plugin-next, @next/swc-win32-x64-msvc, @tybys/wasm-util, @types/json5, @unrs/resolver-binding-win32-x64-msvc, client-only, eslint-config-next, esrecurse, imurmurhash, keyv, language-subtag-registry, language-tags, natural-compare, stable-hash, unrs-resolver.

Licencias especiales con archivos detectados: sharp wasm/Windows (LGPL y combinaciones), axe-core y lightningcss (MPL), caniuse-lite (CC BY), argparse (Python), minimatch transitivo (BlueOak).

## Obligaciones pendientes
- [ ] Recuperar licencias y avisos exactos de los 18 paquetes.
- [ ] Inventariar dependencias y binarios efectivos de producción Linux y bundles distribuidos al navegador.
- [ ] Revisar textos MIT, Apache, BSD, ISC y demás; conservar atribuciones y NOTICE aplicables.
- [ ] Evaluar LGPL/MPL: modificaciones, distribución, acceso al código correspondiente y avisos según licencia y artefacto.
- [ ] Completar THIRD-PARTY-NOTICES.md con textos y atribuciones reales.
- [ ] Revisar recursos SVG y favicon; retirar únicamente los innecesarios tras verificación.

## Proveedores (revisión parcial)
| Servicio | Fuente | Pendiente |
|---|---|---|
| Supabase | https://supabase.com/terms | DPA, región, subprocesadores y cuenta |
| Render | https://render.com/docs/free | Plan de producción, términos y DPA |
| OpenAI | https://openai.com/policies/services-agreement/ | Cuenta API, tratamiento y derechos |
| Cloudflare | https://www.cloudflare.com/es-la/turnstile-privacy-policy/ | Modalidad y privacidad |
| MET Norway | https://api.met.no/doc/TermsOfService | Atribución, cambios, caché y User-Agent |

No sustituir dependencias sin hallazgo concreto. No confundir inventario con cumplimiento final.

## L2.6 — Recursos de plantilla

2026-12-04: `git log` confirma que los cinco SVG de `public/` y `app/favicon.ico` proceden del commit inicial Create Next App (6a1ac49). No se encontraron referencias a los cinco SVG en archivos versionados mediante git grep. Se retiraron file.svg, globe.svg, next.svg, vercel.svg y window.svg. Se conserva favicon.ico temporalmente porque Next.js lo utiliza por convención; sustituirlo por identidad propia aprobada. La procedencia no equivale a verificación de licencia. Pendiente comprobar referencias externas y pruebas tras la limpieza.
