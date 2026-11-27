// twilio-inbound (F11)
// Twilio calls this when someone replies to a TagAlong text. Replying STOP
// switches that person back to app notifications. (Twilio also blocks
// further texts to them on its side.)
//
// Twilio, not the app, calls this, so there is no signed-in user. Instead the
// request must carry a valid X-Twilio-Signature. In Twilio, set the number's
// "A message comes in" webhook to this function's URL, and store the same
// URL in the TWILIO_WEBHOOK_URL secret. Deployed with verify_jwt = false
// (see supabase/config.toml).
import { isFromTwilio } from "../_shared/twilio_signature.ts";
import { adminClient, twilioConfig } from "../_shared/util.ts";

const STOP_WORDS = new Set([
  "STOP",
  "STOPALL",
  "UNSUBSCRIBE",
  "CANCEL",
  "END",
  "QUIT",
  "REVOKE",
  "OPTOUT",
]);

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Not found", { status: 404 });

  const twilio = twilioConfig();
  // 501, not 503: when a function answered 503, Supabase held the request
    // for minutes and then returned an empty reply instead of this message.
  if (!twilio) return new Response("Twilio is not set up", { status: 501 });

  const params = new URLSearchParams(await req.text());
  // The URL must be exactly the one Twilio was given, which isn't always
  // what this function sees behind Supabase's gateway.
  const url = Deno.env.get("TWILIO_WEBHOOK_URL") ?? req.url;
  const signature = req.headers.get("X-Twilio-Signature") ?? "";
  if (!(await isFromTwilio(twilio.authToken, url, params, signature))) {
    return new Response("Bad signature", { status: 403 });
  }

  const from = params.get("From") ?? "";
  const word = (params.get("Body") ?? "").trim().toUpperCase();
  if (from && STOP_WORDS.has(word)) {
    const { error } = await adminClient()
      .from("users")
      .update({ notify_channel: "app" })
      .eq("phone", from);
    if (error) console.error("Could not switch", from, "to app alerts:", error);
  }

  // An empty reply: Twilio sends its own opt-out confirmation.
  return new Response("<Response></Response>", {
    headers: { "Content-Type": "text/xml" },
  });
});
