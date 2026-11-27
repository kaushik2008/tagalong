// places-search (F2)
// Place search for the "Where" field, biased to Berkeley. It exists so the
// Google Places key stays on the server (GOOGLE_PLACES_API_KEY secret)
// instead of shipping inside the app.
//
//   supabase.functions.invoke('places-search', body: {'query': 'asha tea'})
//   -> {places: [{name, address, lat, lng}]}
//
// If it fails or the key isn't set, the app still accepts free text.
import { adminClient, corsHeaders, getUser, json } from "../_shared/util.ts";

// Sather Tower. Results within about 5 km are preferred, not required.
const CAMPUS = { latitude: 37.8721, longitude: -122.2578 };

type GooglePlace = {
  displayName?: { text?: string };
  formattedAddress?: string;
  location?: { latitude: number; longitude: number };
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const user = await getUser(req, adminClient());
    if (!user) return json({ error: "Sign in first." }, 401);

    const { query } = await req.json().catch(() => ({}));
    if (typeof query !== "string" || query.trim().length < 2) {
      return json({ places: [] });
    }

    const apiKey = Deno.env.get("GOOGLE_PLACES_API_KEY");
    // 501, not 503: when a function answered 503, Supabase held the request
    // for minutes and then returned an empty reply instead of this message.
    if (!apiKey) return json({ error: "Place search isn't set up yet." }, 501);

    const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Goog-Api-Key": apiKey,
        // Only these fields are billed and returned.
        "X-Goog-FieldMask":
          "places.displayName,places.formattedAddress,places.location",
      },
      body: JSON.stringify({
        textQuery: query.trim().slice(0, 100),
        maxResultCount: 5,
        locationBias: { circle: { center: CAMPUS, radius: 5000 } },
      }),
    });
    const body = await res.json();
    if (!res.ok) {
      console.error("Google Places error:", body);
      return json({ error: "Place search is unavailable right now." }, 502);
    }

    const places = ((body.places ?? []) as GooglePlace[])
      .filter((p) => p.location && p.displayName?.text)
      .map((p) => ({
        name: p.displayName!.text!,
        address: p.formattedAddress ?? "",
        lat: p.location!.latitude,
        lng: p.location!.longitude,
      }));
    return json({ places });
  } catch (e) {
    console.error(e);
    return json({ error: "Place search is unavailable right now." }, 500);
  }
});
