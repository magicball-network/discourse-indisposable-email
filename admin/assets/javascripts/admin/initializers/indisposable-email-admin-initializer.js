import { withPluginApi } from "discourse/lib/plugin-api";

export default {
  name: "indisposable-email-admin-initializer",

  initialize(container) {
    if (!container.lookup("service:current-user")?.admin) {
      return;
    }

    withPluginApi((api) => {
      api.setAdminPluginIcon("discourse-indisposable-email", "far-envelope");
    });
  },
};
