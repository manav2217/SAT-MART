// POST /functions/v1/manage-staff  (admins only; see handler.ts for the actions)
import { adminClient, userClient } from "../_shared/util.ts";
import { handleManageStaff } from "./handler.ts";

Deno.serve((req) =>
  handleManageStaff(req, {
    async getCaller(r) {
      const supa = userClient(r);
      const { data: { user } } = await supa.auth.getUser();
      if (!user) return null;
      const { data } = await supa.from("profiles").select("role").eq("id", user.id).maybeSingle();
      return { id: user.id, role: data?.role ?? "customer" };
    },
    async createUser({ email, password, full_name }) {
      const { data, error } = await adminClient().auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: full_name ? { full_name } : {},
      });
      if (error) {
        const exists = /already (been )?registered|already exists/i.test(error.message);
        return { error: error.message, alreadyExists: exists };
      }
      return { id: data.user?.id };
    },
    async setRole(userId, role) {
      const { error } = await adminClient().from("profiles").update({ role }).eq("id", userId);
      if (error) throw error;
    },
    async roleOf(userId) {
      const { data } = await adminClient().from("profiles").select("role").eq("id", userId).maybeSingle();
      return data?.role ?? null;
    },
    async updatePassword(userId, password) {
      const { error } = await adminClient().auth.admin.updateUserById(userId, { password });
      return { error: error?.message };
    },
  })
);
