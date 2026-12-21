// Supabase Edge Function: notify-store-order
// Sends FCM HTTP v1 pushes to store staff when an order is assigned.
//
// Deploy:
//   supabase functions deploy notify-store-order --no-verify-jwt
//
// Secrets (same as notify-nearby-drivers):
//   FIREBASE_PROJECT_ID / FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY
//
// Payload:
//   { "order_id": "<uuid>" }
//   or Database Webhook shape: { "type":"INSERT", "record": { "id": "..." } }

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";

type StoreAccountRow = {
  id: string;
  full_name: string | null;
  fcm_token: string | null;
};

Deno.serve(async (req) => {
  try {
    if (req.method !== "POST") {
      return json({ error: "POST only" }, 405);
    }

    const body = await req.json().catch(() => ({}));
    const orderId = extractOrderId(body);
    if (!orderId) {
      return json({ error: "order_id required" }, 400);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const projectId = Deno.env.get("FIREBASE_PROJECT_ID")!;
    const clientEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL")!;
    const privateKey = (Deno.env.get("FIREBASE_PRIVATE_KEY") ?? "").replace(
      /\\n/g,
      "\n",
    );

    if (!projectId || !clientEmail || !privateKey) {
      return json(
        {
          error:
            "Missing FIREBASE_PROJECT_ID / FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY secrets",
        },
        500,
      );
    }

    const admin = createClient(supabaseUrl, serviceKey);

    const { data: order, error: orderErr } = await admin
      .from("orders")
      .select(
        "id, order_number, status, store_status, warehouse_id, warehouse_name, total, customer_name, payment_method",
      )
      .eq("id", orderId)
      .maybeSingle();

    if (orderErr) return json({ error: orderErr.message }, 500);
    if (!order) return json({ error: "order not found" }, 404);

    if (String(order.status ?? "").toLowerCase() !== "placed") {
      return json({ skipped: true, reason: "order not placed" });
    }
    if (String(order.store_status ?? "pending").toLowerCase() !== "pending") {
      return json({ skipped: true, reason: "store already responded" });
    }
    if (!order.warehouse_id) {
      return json({ skipped: true, reason: "no warehouse assigned" });
    }

    const { data: accounts, error: acctErr } = await admin
      .from("store_accounts")
      .select("id, full_name, fcm_token")
      .eq("warehouse_id", order.warehouse_id)
      .eq("is_active", true)
      .not("fcm_token", "is", null);

    if (acctErr) return json({ error: acctErr.message }, 500);

    const rows = (accounts ?? []) as StoreAccountRow[];
    const withToken = rows.filter((r) => (r.fcm_token ?? "").trim().length > 0);
    if (withToken.length === 0) {
      return json({
        sent: 0,
        reason: "no active store staff with fcm_token for this warehouse",
      });
    }

    // One push per unique device token (avoids duplicate cards if two staff
    // rows somehow share a token).
    const uniqueByToken = new Map<string, StoreAccountRow>();
    for (const row of withToken) {
      const token = row.fcm_token!.trim();
      if (!uniqueByToken.has(token)) uniqueByToken.set(token, row);
    }

    const accessToken = await getGoogleAccessToken({
      clientEmail,
      privateKey,
    });

    const orderNumber = String(order.order_number ?? "").trim() ||
      String(order.id).slice(0, 8);
    const total = Math.round(Number(order.total ?? 0));
    const customer = String(order.customer_name ?? "Customer").trim() ||
      "Customer";
    const storeName = String(order.warehouse_name ?? "Store").trim() || "Store";
    const title = `New Order #${orderNumber}`;
    const bodyText =
      `${customer} · ₹${total} · Accept within 60 seconds · ${storeName}`;

    const results: Array<{ account_id: string; ok: boolean; detail?: string }> =
      [];

    for (const row of uniqueByToken.values()) {
      const token = row.fcm_token!.trim();
      // Android is data-only so the closed app can post a repeating buzzer
      // notification and cancel it on Accept/Reject. iOS keeps an alert.
      const message = {
        message: {
          token,
          data: {
            type: "store_order",
            order_id: orderId,
            order_number: orderNumber,
            total: String(total),
            customer_name: customer,
            warehouse_id: String(order.warehouse_id),
            warehouse_name: storeName,
            payment_method: String(order.payment_method ?? "cod"),
            title,
            body: bodyText,
          },
          android: {
            priority: "HIGH",
            ttl: "120s",
            collapseKey: `store_order_${orderId}`,
          },
          apns: {
            headers: {
              "apns-priority": "10",
              "apns-push-type": "alert",
              "apns-expiration": String(Math.floor(Date.now() / 1000) + 120),
              "apns-collapse-id": `store_order_${orderId}`,
            },
            payload: {
              aps: {
                alert: {
                  title,
                  body: bodyText,
                },
                sound: "default",
                contentAvailable: true,
              },
            },
          },
        },
      };

      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(message),
        },
      );

      if (!res.ok) {
        const detail = await res.text();
        results.push({ account_id: row.id, ok: false, detail });
        if (
          detail.includes("UNREGISTERED") ||
          detail.includes("INVALID_ARGUMENT")
        ) {
          await admin
            .from("store_accounts")
            .update({ fcm_token: null })
            .eq("id", row.id)
            .eq("fcm_token", token);
        }
      } else {
        results.push({ account_id: row.id, ok: true });
      }
    }

    return json({
      sent: results.filter((r) => r.ok).length,
      failed: results.filter((r) => !r.ok).length,
      results,
    });
  } catch (error) {
    return json({ error: String(error) }, 500);
  }
});

function extractOrderId(body: Record<string, unknown>): string | null {
  if (typeof body.order_id === "string") return body.order_id;
  const record = body.record as Record<string, unknown> | undefined;
  if (record) {
    if (typeof record.order_id === "string") return record.order_id;
    if (typeof record.id === "string") return record.id;
  }
  return null;
}

async function getGoogleAccessToken(opts: {
  clientEmail: string;
  privateKey: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const claim = {
    iss: opts.clientEmail,
    scope: FCM_SCOPE,
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };

  const encoded =
    `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(claim))}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(opts.privateKey),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(encoded),
  );
  const jwt = `${encoded}.${b64url(signature)}`;

  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!tokenRes.ok) {
    throw new Error(`Google token error: ${await tokenRes.text()}`);
  }
  const jsonBody = await tokenRes.json();
  return jsonBody.access_token as string;
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

function b64url(input: string | ArrayBuffer): string {
  const bytes = typeof input === "string"
    ? new TextEncoder().encode(input)
    : new Uint8Array(input);
  let str = "";
  for (const b of bytes) str += String.fromCharCode(b);
  return btoa(str).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
