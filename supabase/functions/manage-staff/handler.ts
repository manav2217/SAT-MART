// Logic of POST /functions/v1/manage-staff (admins only).
//
// Body, one of:
//   { action: "create", email, password, full_name?, role: "owner"|"delivery" }
//       Creates a dashboard login. The admin tells the person their password;
//       they can change it later from the dashboard's account menu.
//   { action: "reset_password", user_id, password }
//       Sets a new password for a staff member who forgot theirs.
//
// Changing someone's role or removing access is done with the
// set_staff_role() SQL function, not here.
import { corsHeaders, json, serverError } from "../_shared/http.ts";

export type Role = "owner" | "delivery";
export const MIN_PASSWORD = 8;

export interface ManageStaffDeps {
  /** The signed-in caller and their role, or null if not signed in. */
  getCaller(req: Request): Promise<{ id: string; role: string } | null>;
  /** Creates a confirmed email/password user; returns its id or an error message. */
  createUser(a: { email: string; password: string; full_name: string | null }):
    Promise<{ id?: string; error?: string; alreadyExists?: boolean }>;
  /** Sets profiles.role (service role). */
  setRole(userId: string, role: Role): Promise<void>;
  /** Role of an existing profile, or null. */
  roleOf(userId: string): Promise<string | null>;
  updatePassword(userId: string, password: string): Promise<{ error?: string }>;
}

const ADMIN_ROLES = new Set(["owner", "staff"]);
const STAFF_ROLES = new Set(["owner", "staff", "delivery"]);
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function checkPassword(p: unknown): string | null {
  if (typeof p !== "string" || p.length < MIN_PASSWORD) {
    return `Password must be at least ${MIN_PASSWORD} characters.`;
  }
  if (p.length > 72) return "Password is too long (72 characters at most).";
  return null;
}

export async function handleManageStaff(req: Request, deps: ManageStaffDeps): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const caller = await deps.getCaller(req);
    if (!caller) return json({ error: "Please sign in again." }, 401);
    if (!ADMIN_ROLES.has(caller.role)) return json({ error: "Only admins can manage staff." }, 403);

    let b: Record<string, unknown>;
    try {
      b = await req.json();
    } catch {
      return json({ error: "Something was wrong with the request. Please try again." }, 400);
    }

    if (b?.action === "create") {
      const email = String(b.email ?? "").trim().toLowerCase();
      const fullName = String(b.full_name ?? "").trim() || null;
      const role = b.role;
      if (!EMAIL.test(email)) return json({ error: "Please enter a valid email address." }, 400);
      if (role !== "owner" && role !== "delivery") return json({ error: "Choose Admin or Delivery." }, 400);
      const bad = checkPassword(b.password);
      if (bad) return json({ error: bad }, 400);

      const created = await deps.createUser({ email, password: String(b.password), full_name: fullName });
      if (created.alreadyExists) {
        return json({ error: "An account with this email already exists. Change its role in the staff list instead." }, 409);
      }
      if (!created.id) return serverError("manage-staff create", created.error ?? "no id");
      await deps.setRole(created.id, role);
      return json({ ok: true, id: created.id });
    }

    if (b?.action === "reset_password") {
      const userId = String(b.user_id ?? "");
      if (!userId) return json({ error: "Choose a staff member." }, 400);
      const bad = checkPassword(b.password);
      if (bad) return json({ error: bad }, 400);
      const role = await deps.roleOf(userId);
      // Customers sign in with OTP; only staff passwords are managed here.
      if (!role || !STAFF_ROLES.has(role)) return json({ error: "This person is not on the staff list." }, 404);
      const { error } = await deps.updatePassword(userId, String(b.password));
      if (error) return serverError("manage-staff reset_password", error);
      return json({ ok: true });
    }

    return json({ error: "Unknown action." }, 400);
  } catch (e) {
    return serverError("manage-staff", e);
  }
}
