// SABINAPP L4.6.7I.3E.4.7H.12
// Validacion compartida de destinos publicitarios.

export function getSafeTargetUrl(
  value: string | null | undefined,
): string | null {
  const url = value?.trim() ?? "";

  if (!url || url.length > 2048) {
    return null;
  }

  if (/[\s\\]/.test(url)) {
    return null;
  }

  if (Array.from(url).some((char) => {
    const code = char.charCodeAt(0);
    return code < 32 || code === 127;
  })) {
    return null;
  }

  if (/%(?:00|09|0a|0d|5c)/i.test(url)) {
    return null;
  }

  // Landings internas de Sabinapp.
  if (/^\/negocio\/[a-z0-9]+(?:-[a-z0-9]+)*$/.test(url)) {
    return url;
  }

  // Llamadas telefonicas.
  if (/^tel:\+?[0-9]{7,15}$/i.test(url)) {
    return url;
  }

  // Correo electronico sin parametros adicionales.
  if (/^mailto:[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/i.test(url)) {
    return url;
  }

  // Enlaces externos HTTPS.
  if (/^https:\/\//i.test(url)) {
    try {
      const parsed = new URL(url);

      if (
        parsed.protocol !== "https:" ||
        !parsed.hostname ||
        parsed.username ||
        parsed.password
      ) {
        return null;
      }

      return parsed.href;
    } catch {
      return null;
    }
  }

  return null;
}
