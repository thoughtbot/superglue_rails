import * as Turbo from "@hotwired/turbo";
import { createApp } from "@thoughtbot/superglue/turbo";
import { buildVisitAndRemote } from "./application_visit";
import { pageIdentifierToPageComponent } from "./page_to_page_mapping";
import { Layout } from "./components";

/**
 * Turbo drives navigation: visits, form submissions and history. Superglue
 * renders the pages whose HTML carries their page JSON (`superglue_page_script`
 * in your layout) with React, and leaves every other page to Turbo.
 */
if (typeof window !== "undefined") {
  document.addEventListener("DOMContentLoaded", function () {
    createApp({
      Turbo,
      // The base url prefixed to all calls made by `visit` and `remote`.
      baseUrl: window.location.origin,
      // Mapping between the page identifier to page component
      mapping: pageIdentifierToPageComponent,
      // Wraps every page. It gets the handlers for data-sg-remote.
      Layout,
      // Wraps `visit` and `remote`, e.g. for error handling. A visit fetches
      // the page as JSON; `navigateTo` then hands it to Turbo.
      buildVisitAndRemote,
    });
  });
}
