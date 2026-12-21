// Sets a new password for a store/admin login. No email reset link.
//
// Deploy:
//   supabase functions deploy store-reset-password
//
// Body: { "email": "store@example.com", "password": "new-password" }

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

Deno.serve(async (req) => {
  try {
    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: cors() });
    }
    if (req.method !== "POST") {
      return json({ error: "POST only" }, 405);
    }

    const body = await req.json().catch(() => ({}));
    const email = String(body.email ?? "").trim().toLowerCase();
    const password = String(body.password ?? "");

    if (!email || !email.includes("@")) {
      return json({ error: "Enter a valid store email." }, 400);
    }
    if (password.length < 6) {
      return json({ error: "Password must be at least 6 characters." }, 400);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(supabaseUrl, serviceKey);

    const userId = await resolveUserId(admin, email);
    if (!userId) {
      return json(
        { error: "No store login found for this email. Contact Sheetal Admin." },
        404,
      );
    }

    const { error: updateError } = await admin.auth.admin.updateUserById(
      userId,
      { password },
    );
    if (updateError) {
      return json({ error: updateError.message }, 400);
    }

    return json({ ok: true });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});

async function resolveUserId(
  admin: ReturnType<typeof createClient>,
  email: string,
): Promise<string | null> {
  const { data: storeRow } = await admin
    .from("store_accounts")
    .select("id, is_active")
    .ilike("email", email)
    .maybeSingle();

  if (storeRow?.id && storeRow.is_active !== false) {
    return String(storeRow.id);
  }

  const authId = await findAuthUserIdByEmail(admin, email);
  if (!authId) return null;

  const { data: byId } = await admin
    .from("store_accounts")
    .select("id, is_active")
    .eq("id", authId)
    .maybeSingle();

  if (byId?.id && byId.is_active !== false) {
    return String(byId.id);
  }

  // Admin logins used by this same app.
  return authId;
}

async function findAuthUserIdByEmail(
  admin: ReturnType<typeof createClient>,
  email: string,
): Promise<string | null> {
  try {
    const getter = (admin.auth.admin as { getUserByEmail?: (e: string) => Promise<{ data?: { user?: { id?: string } | null }; error?: unknown }> }).getUserByEmail;
    if (typeof getter === "function") {
      const { data } = await getter(email);
      if (data?.user?.id) return data.user.id;
    }
  } catch (_) {}

  for (let page = 1; page <= 10; page++) {
    const { data, error } = await admin.auth.admin.listUsers({
      page,
      perPage: 200,
    });
    if (error) break;
    const hit = (data.users ?? []).find(
      (u) => (u.email ?? "").toLowerCase() === email,
    );
    if (hit?.id) return hit.id;
    if ((data.users ?? []).length < 200) break;
  }
  return null;
}

function cors(): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
  };
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors(), "Content-Type": "application/json" },
  });
}
