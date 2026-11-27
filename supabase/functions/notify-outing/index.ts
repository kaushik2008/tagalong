// notify-outing (F12)
// Tells everyone an outing was shared with, once each, by the channel each
// person chose: app notification, text or phone call.
//
// The app calls this right after create_outing():
//   supabase.functions.invoke('notify-outing', body: {'outing_id': id})
//
// Who is told, and how, is decided in the database by
// queue_outing_notifications(); see supabase/migrations/…_alerts.sql for the
// rules. This function only does the sending.
//
// Without Twilio secrets it runs in free mode: texts stay queued for the
// host's own phone to send (the app then calls claim_device_sms_targets()),
// and calls go out as app notifications instead.
import { connectFcm, type Fcm, sendPush } from "../_shared/fcm.ts";
import {
  adminClient,
  corsHeaders,
  getUser,
  json,
  twilioConfig,
  twilioPost,
} from "../_shared/util.ts";

type Recipient = {
  notification_id: string;
  user_id: string;
  channel: "app" | "text" | "call";
  phone: string | null;
  push_token: string | null;
};

type Queued = {
  skipped?: "public" | "series" | "daily_limit" | "cancelled";
  message?: string;
  title?: string;
  recipients: Recipient[];
};

function escapeXml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const admin = adminClient();
    const user = await getUser(req, admin);
    if (!user) return json({ error: "Sign in first." }, 401);

    const { outing_id: outingId } = await req.json().catch(() => ({}));
    if (typeof outingId !== "string") {
      return json({ error: "outing_id is required." }, 400);
    }

    // The database checks that this user hosts the outing, applies the
    // limits and returns one queued notification per person.
    const { data, error } = await admin.rpc("queue_outing_notifications", {
      p_outing_id: outingId,
      p_host_id: user.id,
    });
    if (error) return json({ error: error.message }, 400);

    const queued = data as Queued;
    const sms = queued.message ?? "";
    // Pushes and calls don't need the texting opt-out line.
    const spoken = sms.replace(" Reply STOP to opt out.", "");
    const title = queued.title ?? "New outing";

    const twilio = twilioConfig();
    const canSend = twilio !== null && twilio.fromNumber !== null;
    let fcm: Fcm | null = null;
    try {
      fcm = await connectFcm();
    } catch (e) {
      console.error("Firebase is not available, staying in-app:", e);
    }

    const result = { app: 0, text: 0, call: 0, failed: 0, device_sms_pending: 0 };

    const finish = (
      r: Recipient,
      fields: { status: "sent" | "failed"; provider_id?: string | null; channel?: string },
    ) => admin.from("notifications").update(fields).eq("id", r.notification_id);

    // An app notification is the row itself (the app lists them); a push on
    // top of it is a bonus when the person has a phone token.
    const sendApp = async (r: Recipient, channelChanged = false) => {
      let providerId: string | null = null;
      if (fcm && r.push_token) {
        try {
          providerId = await sendPush(fcm, r.push_token, title, spoken, {
            outing_id: outingId,
          });
        } catch (e) {
          console.error(`Push to ${r.user_id} failed:`, e);
        }
      }
      await finish(r, {
        status: "sent",
        provider_id: providerId,
        ...(channelChanged ? { channel: "app" } : {}),
      });
      result.app++;
    };

    await Promise.all(queued.recipients.map(async (r) => {
      try {
        if (r.channel === "text") {
          if (!canSend || !r.phone) {
            // Free mode: left queued for claim_device_sms_targets().
            result.device_sms_pending++;
            return;
          }
          const sent = await twilioPost(
            twilio!,
            `https://api.twilio.com/2010-04-01/Accounts/${twilio!.accountSid}/Messages.json`,
            { To: r.phone, From: twilio!.fromNumber!, Body: sms },
          );
          await finish(r, { status: "sent", provider_id: String(sent.sid) });
          result.text++;
        } else if (r.channel === "call") {
          if (!canSend || !r.phone) {
            // Calls aren't possible in free mode.
            await sendApp(r, true);
            return;
          }
          const call = await twilioPost(
            twilio!,
            `https://api.twilio.com/2010-04-01/Accounts/${twilio!.accountSid}/Calls.json`,
            {
              To: r.phone,
              From: twilio!.fromNumber!,
              Twiml: `<Response><Say>${escapeXml(spoken)}</Say></Response>`,
            },
          );
          await finish(r, { status: "sent", provider_id: String(call.sid) });
          result.call++;
        } else {
          await sendApp(r);
        }
      } catch (e) {
        console.error(`Alert to ${r.user_id} failed:`, e);
        await finish(r, { status: "failed" });
        result.failed++;
      }
    }));

    return json({ skipped: queued.skipped ?? null, ...result });
  } catch (e) {
    console.error(e);
    return json({ error: "Something went wrong sending alerts." }, 500);
  }
});
