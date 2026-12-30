import { createClient } from "npm:@supabase/supabase-js@2";

const COMMUNITY_URL = "https://vinyldigstore-sketch.github.io/vinyl-dig-community/";
const ALLOWED_ORIGINS = new Set(["https://vinyldigstore.com", "https://www.vinyldigstore.com"]);

function cors(origin: string | null) {
  const allowed = origin && ALLOWED_ORIGINS.has(origin) ? origin : "https://vinyldigstore.com";
  return {
    "Access-Control-Allow-Origin": allowed,
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
    "Cache-Control": "no-store",
  };
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const headers = cors(origin);

  if (req.method === "OPTIONS") {
    return new Response("ok", { headers });
  }
  if (req.method !== "POST" || !origin || !ALLOWED_ORIGINS.has(origin)) {
    return new Response(JSON.stringify({ error: "Origin or method not allowed." }), {
      status: 403, headers: { ...headers, "Content-Type": "application/json" },
    });
  }

  try {
    const authorization = req.headers.get("Authorization") || "";
    const accessToken = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
    if (!accessToken) {
      return new Response(JSON.stringify({ error: "A signed-in session is required." }), {
        status: 401, headers: { ...headers, "Content-Type": "application/json" },
      });
    }

    const url = Deno.env.get("SUPABASE_URL");
    const publishableKeys = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") || "{}");
    const secretKeys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") || "{}");
    const publishableKey = publishableKeys.default || Deno.env.get("SUPABASE_ANON_KEY");
    const secretKey = secretKeys.default || Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !publishableKey || !secretKey) {
      throw new Error("Supabase function keys are not configured.");
    }

    const userClient = createClient(url, publishableKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser(accessToken);
    if (userError || !userData.user?.email) {
      return new Response(JSON.stringify({ error: "The supplied session is invalid or expired." }), {
        status: 401, headers: { ...headers, "Content-Type": "application/json" },
      });
    }

    const admin = createClient(url, secretKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const { data, error } = await admin.auth.admin.generateLink({
      type: "magiclink",
      email: userData.user.email,
      options: { redirectTo: COMMUNITY_URL },
    });
    if (error || !data?.properties?.action_link) {
      console.error("[community-sso] link generation failed", error?.message || "Missing action link");
      return new Response(JSON.stringify({
        error: "Could not create a sign-in handoff. Check the Supabase Auth redirect URL allowlist for the Community URL.",
      }), { status: 400, headers: { ...headers, "Content-Type": "application/json" } });
    }

    return new Response(JSON.stringify({ action_link: data.properties.action_link }), {
      status: 200,
      headers: { ...headers, "Content-Type": "application/json" },
    });
  } catch (error) {
    console.error("[community-sso] unexpected error", error instanceof Error ? error.message : "unknown");
    return new Response(JSON.stringify({ error: "The sign-in handoff could not be completed." }), {
      status: 500, headers: { ...headers, "Content-Type": "application/json" },
    });
  }
});