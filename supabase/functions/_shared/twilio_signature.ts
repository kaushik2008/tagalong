// Checks that a webhook request really came from Twilio.
// Twilio signs each request: HMAC-SHA1, keyed with the account's auth token,
// over the full webhook URL followed by every POST field (name then value)
// in alphabetical order, base64-encoded in the X-Twilio-Signature header.

export async function twilioSignature(
  authToken: string,
  url: string,
  params: URLSearchParams,
): Promise<string> {
  const sorted = [...params.entries()].sort(([a], [b]) =>
    a < b ? -1 : a > b ? 1 : 0
  );
  const payload = url + sorted.map(([name, value]) => name + value).join("");
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(authToken),
    { name: "HMAC", hash: "SHA-1" },
    false,
    ["sign"],
  );
  const mac = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(payload),
  );
  return btoa(String.fromCharCode(...new Uint8Array(mac)));
}

export async function isFromTwilio(
  authToken: string,
  url: string,
  params: URLSearchParams,
  signature: string,
): Promise<boolean> {
  const expected = await twilioSignature(authToken, url, params);
  // Compare without revealing where the first difference is.
  if (expected.length !== signature.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) {
    diff |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
  }
  return diff === 0;
}
