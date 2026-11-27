// Firebase Cloud Messaging (HTTP v1): app notifications on phones.
// Needs the FCM_SERVICE_ACCOUNT secret: the service-account JSON from
// Firebase console > Project settings > Service accounts.

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

export type Fcm = { projectId: string; accessToken: string };

function base64Url(data: ArrayBuffer | string): string {
  const bytes = typeof data === "string"
    ? new TextEncoder().encode(data)
    : new Uint8Array(data);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const base64 = pem
    .replace(/-----[^-]+-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

/**
 * Signs in to Firebase as the service account. Returns null when
 * FCM_SERVICE_ACCOUNT isn't set, in which case alerts stay in-app only.
 */
export async function connectFcm(): Promise<Fcm | null> {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return null;
  const account = JSON.parse(raw) as ServiceAccount;

  const now = Math.floor(Date.now() / 1000);
  const unsigned = [
    base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" })),
    base64Url(JSON.stringify({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })),
  ].join(".");

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64Url(signature)}`,
    }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`Firebase sign-in failed: ${JSON.stringify(body)}`);
  return { projectId: account.project_id, accessToken: body.access_token };
}

/** Sends one push. Returns Firebase's message id. */
export async function sendPush(
  fcm: Fcm,
  pushToken: string,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<string> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${fcm.projectId}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${fcm.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: { token: pushToken, notification: { title, body }, data },
      }),
    },
  );
  const result = await res.json();
  if (!res.ok) throw new Error(result?.error?.message ?? `FCM error ${res.status}`);
  return result.name as string;
}
