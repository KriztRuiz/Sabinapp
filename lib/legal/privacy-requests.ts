export const PRIVACY_REQUEST_KINDS = [
  ["access", "Acceso a mis datos"],
  ["rectification", "Rectificación de mis datos"],
  ["cancellation", "Cancelación de mis datos"],
  ["opposition", "Oposición al tratamiento"],
  ["consent_revocation", "Revocación de consentimiento"],
  ["account_closure", "Solicitud de cierre de cuenta"],
] as const;

export const PRIVACY_STATUS: Record<string,string> = {
  received:"Recibida",in_review:"En revisión",awaiting_information:"En espera de información"
};
export const PRIVACY_EVENTS: Record<string,string> = {
  received:"Solicitud recibida",review_started:"Revisión iniciada",
  information_requested:"Información solicitada",information_provided:"Información proporcionada"
};
export function privacyKindLabel(value:string) {
  return PRIVACY_REQUEST_KINDS.find(([key])=>key===value)?.[1] ?? value;
}
export type PrivacyRequest = {
  id:string;request_kind:string;description:string;status:string;received_at:string;updated_at:string;
};
export type PrivacyEvent = {id:string;event_kind:string;message:string|null;created_at:string};
export const PAGE_SIZE = 25;
export function privacyPage(value?:string) {
  const n=Number(value??"1");
  return Number.isInteger(n)&&n>=1?Math.min(n,401):1;
}
