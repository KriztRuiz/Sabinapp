export function hasExpiredEmailLink(url: URL) {
  const fragment = new URLSearchParams(url.hash.slice(1));
  return [url.searchParams, fragment].some(
    (params) => params.get("error_code") === "otp_expired",
  );
}
