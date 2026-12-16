export type LegalDocument = {
  id: string;
  document_key: string;
  version: string;
  title: string;
  body: string;
  receipt_kind: "notice_acknowledged" | "agreement_accepted" | "information_only";
  required_for_account: boolean;
  content_sha256: string;
  published_at: string;
  retired_at: string | null;
};

export type LegalReceipt = {
  document_id: string;
  document_key: string;
  version: string;
  title: string;
  receipt_kind: "notice_acknowledged" | "agreement_accepted";
  content_sha256: string;
  recorded_at: string;
};

export const LEGAL_DOCUMENTS = [
  ["privacy_notice", "Aviso de privacidad"],
  ["terms", "Términos y condiciones"],
  ["business_publication", "Política de publicación"],
  ["community_rules", "Normas comunitarias"],
  ["commercial_ads", "Política comercial y publicitaria"],
  ["editorial", "Política editorial"],
  ["cookies", "Cookies y tecnologías de seguimiento"],
] as const;

export function formatLegalDate(value: string) {
  return new Intl.DateTimeFormat("es-MX", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: "America/Monterrey",
  }).format(new Date(value));
}

export const LEGAL_ID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
