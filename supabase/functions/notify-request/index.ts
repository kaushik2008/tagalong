// notify-request (F9)
// Phone notifications for "approve requests": tells the host when someone
// asks to join, and tells that person when the host accepts or declines.
//
//   supabase.functions.invoke('notify-request', body: {'outing_id': id})
//   -> {notified: 1, pushed: 1, failed: 0}
//
// The app calls this right after join_outing() or respond_join_request().
// Those database functions have already written the notification rows, which
// is what the inbox shows. This only adds the notification on the phone, for
// people whose phone is registered.
//
// The database decides what there is to send (claim_request_notifications),
// from what the caller really did on that outing, and hands each one out
// once. So calling this at any other time, or twice, sends nothing.
import { connectFcm, type Fcm, sendPush } from "../_shared/fcm.ts";
import { adminClient, corsHeaders, getUser, json } from "../_shared/util.ts";

type Claimed = {
  notification_id: string;
  user_id: string;
  kind: "join_request" | "request_accepted" | "request_declined";
  push_token: string | null;
  title: string;
  body: string;
};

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

    const { data, error } = await admin.rpc("claim_request_notifications", {
      p_outing_id: outingId,
      p_actor_id: user.id,
    });
    if (error) return json({ error: error.message }, 400);
    const claimed = (data ?? []) as Claimed[];

    const result = { notified: claimed.length, pushed: 0, failed: 0 };
    if (claimed.length === 0) return json(result);

    let fcm: Fcm | null = null;
    try {
      fcm = await connectFcm();
    } catch (e) {
      console.error("Firebase is not available, staying in-app:", e);
    }

    await Promise.all(claimed.map(async (n) => {
      // No Firebase, or no phone registered: the inbox row is the notification.
      if (!fcm || !n.push_token) return;
      try {
        const messageId = await sendPush(fcm, n.push_token, n.title, n.body, {
          outing_id: outingId,
          kind: n.kind,
        });
        await admin.from("notifications")
          .update({ provider_id: messageId })
          .eq("id", n.notification_id);
        result.pushed++;
      } catch (e) {
        console.error(`Push to ${n.user_id} failed:`, e);
        result.failed++;
      }
    }));

    return json(result);
  } catch (e) {
    console.error(e);
    return json({ error: "Something went wrong sending the notification." }, 500);
  }
});
