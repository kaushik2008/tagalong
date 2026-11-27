// Helpers shared by the Edge Functions.
import { createClient, type SupabaseClient, type User } from "jsr:@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/**
 * A client with the service-role key. It bypasses row-level security, so it
 * only ever lives here on the server. SUPABASE_URL and
 * SUPABASE_SERVICE_ROLE_KEY are provided to every Edge Function by Supabase.
 */
export function adminClient(): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
}

/** The signed-in student who made the request, or null. */
export async function getUser(
  req: Request,
  admin: SupabaseClient,
): Promise<User | null> {
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return null;
  const { data, error } = await admin.auth.getUser(token);
  return error ? null : data.user;
}

export type TwilioConfig = {
  accountSid: string;
  authToken: string;
  /** The TagAlong number texts and calls come from, e.g. +15105550100. */
  fromNumber: string | null;
  /** Twilio Verify service used for one-time codes. */
  verifyServiceSid: string | null;
};

/** Twilio settings from Supabase secrets, or null when Twilio isn't set up. */
export function twilioConfig(): TwilioConfig | null {
  const accountSid = Deno.env.get("TWILIO_ACCOUNT_SID");
  const authToken = Deno.env.get("TWILIO_AUTH_TOKEN");
  if (!accountSid || !authToken) return null;
  return {
    accountSid,
    authToken,
    fromNumber: Deno.env.get("TWILIO_FROM_NUMBER") ?? null,
    verifyServiceSid: Deno.env.get("TWILIO_VERIFY_SERVICE_SID") ?? null,
  };
}

/** POSTs a form to a Twilio API and returns the parsed JSON, or throws. */
export async function twilioPost(
  cfg: TwilioConfig,
  url: string,
  params: Record<string, string>,
): Promise<Record<string, unknown>> {
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: "Basic " + btoa(`${cfg.accountSid}:${cfg.authToken}`),
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams(params),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(
      typeof body.message === "string" ? body.message : `Twilio error ${res.status}`,
    );
  }
  return body;
}

/** "(510) 555-0123" -> "+15105550123". Returns null if it isn't a US number. */
export function toE164(input: string): string | null {
  const digits = input.replace(/\D/g, "");
  if (digits.length === 10) return `+1${digits}`;
  if (digits.length === 11 && digits.startsWith("1")) return `+${digits}`;
  return null;
}
