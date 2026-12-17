import Link from "next/link";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { grantOwn, withdrawOwn, grantGuardian, withdrawGuardian } from "./actions";

type Offer={policy_version:string;consent_text:string;content_sha256:string;release_epoch:string;withdrawal_revision:string};
type OwnOffer=Offer&{context_age:string;context_link_id:string|null};
type Status={feature_enabled:boolean;policy_version:string|null;consent_effective:boolean};
type GuardianLink={id:string;my_side:string;status:string;relationship:string};
const path="/dashboard/perfil/estadisticas";
const notices:Record<string,string>={saved:"Tu elección se registró. Esto no inicia todavía la recopilación ni genera un resumen.",withdrawn:"Se registró el retiro de tu autorización. Puedes consultar tus derechos de privacidad para gestionar información existente.",failed:"No se pudo registrar. Consulta las condiciones vigentes y vuelve a intentarlo.",invalid:"La autorización no es válida. Vuelve a consultar las condiciones."};
function OfferFields({offer}:{offer:Offer}) {
  return <>
    <p className="text-sm text-gray-600">Versión {offer.policy_version}</p>
    <div className="max-h-80 overflow-y-auto whitespace-pre-wrap break-words rounded-lg border bg-gray-50 p-4 text-sm leading-6">{offer.consent_text}</div>
    <input type="hidden" name="version" value={offer.policy_version}/>
    <input type="hidden" name="hash" value={offer.content_sha256}/>
    <input type="hidden" name="epoch" value={offer.release_epoch}/>
    <input type="hidden" name="revision" value={offer.withdrawal_revision}/>
  </>;
}
export default async function PersonalStatisticsPage({searchParams}:{searchParams:Promise<{result?:string;vinculacion?:string}>}) {
  const supabase=await createClient();
  const {data:{user}}=await supabase.auth.getUser();
  if(!user)redirect("/auth/login");
  const params=await searchParams;
  const [statusResult,offerResult,linksResult]=await Promise.all([
    supabase.rpc("get_my_personal_summary_status"),
    supabase.rpc("get_my_personal_summary_offer_v2"),
    supabase.rpc("get_my_guardian_links")
  ]);
  const status=(statusResult.data as Status[]|null)?.[0];
  const offer=(offerResult.data as OwnOffer[]|null)?.[0];
  const links=((linksResult.data??[]) as GuardianLink[]).filter(r=>r.my_side==="guardian");
  const selected=links.find(r=>r.id===params.vinculacion);
  const guardianResult=selected&&selected.status==="approved"&&status?.feature_enabled===true?await supabase.rpc("get_my_guardian_summary_offer",{p_link_id:selected.id}):null;
  const guardianOffer=(guardianResult?.data as Offer[]|null)?.[0];
  return <main className="mx-auto max-w-4xl space-y-6 px-6 py-10 text-gray-950">
    <Link href="/dashboard/perfil" className="font-semibold text-orange-700 underline">Volver al perfil</Link>
    <h1 className="text-3xl font-bold">Preferencias de estadísticas personales</h1>
    <p className="text-gray-700">Mi año en Sabinapp será una función voluntaria y privada. No se usa esta autorización para publicidad personalizada. Las estadísticas no se compartirán automáticamente.</p>
    <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-900">Beta: no se recopilan datos para resúmenes personales mediante esta función. La disponibilidad y el tratamiento definitivo requieren revisión y pruebas previas.</p>
    {params.result&&notices[params.result]&&<p role="status" className="rounded-lg border p-4">{notices[params.result]}</p>}
    <section className="space-y-4 rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Mi autorización</h2>
      {statusResult.error||offerResult.error?<p role="alert">No se pudieron consultar las condiciones actuales.</p>:!status?.feature_enabled?<p>La autorización opcional todavía no está habilitada.</p>:<p>{status.consent_effective?"Autorización vigente registrada.":"Autorización no vigente. Para una cuenta adolescente se requiere también la elección de su representante acreditado."}</p>}
      {status?.feature_enabled===true&&offer&&!status.consent_effective&&<form action={grantOwn} className="space-y-3">
        <OfferFields offer={offer}/>
        <input type="hidden" name="age" value={offer.context_age}/>
        <input type="hidden" name="context_link" value={offer.context_link_id??""}/>
        <label className="flex items-start gap-2 text-sm"><input type="checkbox" name="confirmed" required className="mt-1"/>Quiero participar voluntariamente conforme al texto de esta autorización. Entiendo que puedo retirarla.</label>
        <button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Registrar mi elección</button>
      </form>}
      <form action={withdrawOwn}><button className="rounded-lg border border-red-300 px-4 py-2 font-semibold text-red-800">Retirar mi autorización</button></form>
    </section>
    <section className="space-y-4 rounded-xl border bg-white p-5">
      <h2 className="text-xl font-bold">Autorizaciones como representante</h2>
      <p className="text-sm text-gray-700">Una autorización específica no permite consultar la actividad ni el resumen privado del adolescente. Su participación también requiere su propia elección.</p>
      {linksResult.error?<p role="alert">No se pudieron consultar tus vinculaciones.</p>:!links.length?<p>No tienes vinculaciones como representante.</p>:<ul className="divide-y">{links.map(r=><li key={r.id} className="py-3"><Link href={path+"?vinculacion="+r.id} className="font-semibold text-orange-700 underline">Vinculación {r.id.slice(0,8)}</Link><p className="text-sm text-gray-600">{r.status==="approved"?"Aprobada":r.status==="pending_review"?"Pendiente":r.status==="revoked"?"Revocada":"Rechazada"}</p></li>)}</ul>}
      {selected&&<div className="space-y-3 rounded-lg border p-4">
        <h3 className="font-bold">Vinculación {selected.id.slice(0,8)}</h3>
        {guardianResult?.error?<p role="alert">No se pudo consultar la autorización.</p>:guardianOffer?<form action={grantGuardian} className="space-y-3"><OfferFields offer={guardianOffer}/><input type="hidden" name="link_id" value={selected.id}/><label className="flex items-start gap-2 text-sm"><input type="checkbox" name="confirmed" required className="mt-1"/>Autorizo específicamente esta finalidad voluntaria conforme al texto mostrado, en mi calidad de representante acreditado.</label><button className="rounded-lg bg-orange-700 px-4 py-2 font-semibold text-white">Registrar autorización</button></form>:<p>La autorización no está disponible para esta vinculación.</p>}
        <form action={withdrawGuardian}><input type="hidden" name="link_id" value={selected.id}/><button className="rounded-lg border border-red-300 px-4 py-2 font-semibold text-red-800">Retirar autorización estadística</button></form>
      </div>}
      <Link href="/dashboard/perfil/vinculacion" className="font-semibold text-orange-700 underline">Consultar vinculaciones</Link>
    </section>
    <Link href="/dashboard/perfil/privacidad" className="inline-flex font-semibold text-orange-700 underline">Gestionar solicitudes de privacidad y derechos ARCO</Link>
  </main>;
}
