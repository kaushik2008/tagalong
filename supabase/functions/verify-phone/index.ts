// verify-phone (F11)
// Adds, confirms or removes the phone number used for text and call alerts.
// The number is confirmed with a one-time code (Twilio Verify) and an
// explicit opt-in before it is saved. This is the only code that writes
// users.phone.
//
//   {action: 'start', phone: '(510) 555-0123'}           sends a code
//   {action: 'check', phone, code: '123456', opt_in: true} confirms and saves
//   {action: 'remove'}                                    back to app alerts
import {
  adminClient,
  corsHeaders,
  getUser,
  json,
  toE164,
  twilioConfig,
  twilioPost,
} from "../_shared/util.ts";

type Body = {
  action?: "start" | "check" | "remove";
  phone?: string;
  code?: string;
  opt_in?: boolean;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const admin = adminClient();
    const user = await getUser(req, admin);
    if (!user) return json({ error: "Sign in first." }, 401);

    const body = (await req.json().catch(() => ({}))) as Body;

    if (body.action === "remove") {
      const { error } = await admin.from("users").update({
        notify_channel: "app",
        phone: null,
        phone_verified_at: null,
        sms_opt_in_at: null,
      }).eq("id", user.id);
      if (error) throw error;
      return json({ ok: true });
    }

    const phone = toE164(body.phone ?? "");
    if (!phone) return json({ error: "Enter a 10-digit phone number." }, 400);

    const twilio = twilioConfig();
    if (!twilio || !twilio.verifyServiceSid) {
      // 501, not 503: when a function answered 503, Supabase held the request
    // for minutes and then returned an empty reply instead of this message.
      return json({ error: "Phone confirmation isn't set up yet." }, 501);
    }
    const verifyUrl =
      `https://verify.twilio.com/v2/Services/${twilio.verifyServiceSid}`;

    if (body.action === "start") {
      await twilioPost(twilio, `${verifyUrl}/Verifications`, {
        To: phone,
        Channel: "sms",
      });
      return json({ ok: true });
    }

    if (body.action === "check") {
      if (body.opt_in !== true) {
        return json({ error: "Tick the box to agree to texts and calls." }, 400);
      }
      if (!/^\d{6}$/.test(body.code ?? "")) {
        return json({ error: "Enter the 6-digit code." }, 400);
      }
      const check = await twilioPost(twilio, `${verifyUrl}/VerificationCheck`, {
        To: phone,
        Code: body.code!,
      });
      if (check.status !== "approved") {
        return json({ error: "That code isn't right. Try again." }, 400);
      }

      const now = new Date().toISOString();
      const { error } = await admin.from("users").update({
        phone,
        phone_verified_at: now,
        sms_opt_in_at: now,
      }).eq("id", user.id);
      if (error) {
        // 23505 = the unique constraint on users.phone.
        if (error.code === "23505") {
          return json({ error: "Another account already uses that number." }, 400);
        }
        throw error;
      }
      return json({ ok: true });
    }

    return json({ error: "action must be start, check or remove." }, 400);
  } catch (e) {
    console.error(e);
    const message = e instanceof Error ? e.message : "Something went wrong.";
    return json({ error: message }, 500);
  }
});
