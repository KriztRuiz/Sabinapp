"use client";

import { useEffect, useRef, useState, useTransition, type ComponentProps } from "react";
import { useRouter } from "next/navigation";
import { NewBusinessForm } from "./new-business-form";
import { acceptRestrictedNotice } from "./actions";
import { RESTRICTED_NOTICE_TITLE, RESTRICTED_NOTICE_PARAGRAPHS, RESTRICTED_NOTICE_VERSION } from "@/lib/legal/restricted-notice";

type Props = Omit<ComponentProps<typeof NewBusinessForm>, "creationRequestId">;

export function RestrictedNoticeGate(props: Props) {
  const router = useRouter();
  const dialog = useRef<HTMLDialogElement>(null);
  const [accepted, setAccepted] = useState(false);
  const [requestId, setRequestId] = useState<string | null>(null);
  const [error, setError] = useState("");
  const [pending, startTransition] = useTransition();
  const cancelled = useRef(false);

  useEffect(() => {
    const element = dialog.current;
    if (!element || requestId) return;
    if (!element.open) element.showModal();
    return () => { if (element.open) element.close(); };
  }, [requestId]);

  function cancel() {
    cancelled.current = true;
    router.replace("/dashboard/negocios");
  }

  if (requestId) return <NewBusinessForm {...props} creationRequestId={requestId} />;

  return (
    <dialog ref={dialog} aria-labelledby="restricted-notice-title"
      onCancel={(event) => { event.preventDefault(); cancel(); }}
      className="fixed inset-0 m-auto max-h-[90dvh] w-[calc(100%-2rem)] max-w-xl overflow-y-auto rounded-3xl border border-gray-200 bg-white p-6 text-gray-950 shadow-2xl backdrop:bg-black/75">
      <div className="flex items-start justify-between gap-4">
        <h2 id="restricted-notice-title" className="text-xl font-black">{RESTRICTED_NOTICE_TITLE}</h2>
        <button type="button" aria-label="Cancelar registro" onClick={cancel} className="rounded-lg border px-3 py-1 text-xl">×</button>
      </div>
      <div className="my-4 space-y-3 text-sm leading-relaxed text-gray-700">
        {RESTRICTED_NOTICE_PARAGRAPHS.map((paragraph) => <p key={paragraph}>{paragraph}</p>)}
        <p className="text-xs text-gray-500">Versión {RESTRICTED_NOTICE_VERSION}</p>
      </div>
      <label className="flex items-start gap-3 rounded-xl border p-3 text-sm">
        <input type="checkbox" checked={accepted} disabled={pending} onChange={(event) => setAccepted(event.target.checked)} className="mt-1 accent-orange-600" />
        He leído y acepto el aviso sobre actividades y contenido restringido.
      </label>
      {error && <p role="alert" className="mt-3 text-sm text-red-700">{error}</p>}
      <button type="button" disabled={!accepted || pending} onClick={() => {
        if (!accepted || pending) return;
        setError("");
        startTransition(async () => {
          try {
            const result = await acceptRestrictedNotice(accepted, RESTRICTED_NOTICE_VERSION);
            if (cancelled.current) return;
            if (result.requestId) setRequestId(result.requestId);
            else setError(result.error ?? "No se pudo registrar la aceptación.");
          } catch {
            if (!cancelled.current) setError("No se pudo registrar la aceptación. Intenta nuevamente.");
          }
        });
      }} className="mt-4 w-full rounded-xl bg-orange-600 px-4 py-3 font-bold text-white disabled:cursor-not-allowed disabled:bg-gray-400">
        {pending ? "Guardando aceptación…" : "Continuar"}
      </button>
      <button type="button" onClick={cancel} className="mt-2 w-full rounded-xl border px-4 py-3 text-sm font-semibold">Cancelar registro</button>
    </dialog>
  );
}
