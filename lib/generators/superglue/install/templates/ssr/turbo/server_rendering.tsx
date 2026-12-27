import { createApp } from "@thoughtbot/superglue/turbo";
import { buildVisitAndRemote } from "./application_visit";
import { pageIdentifierToPageComponent } from "./page_to_page_mapping";
import { renderToString } from "react-dom/server";
import { Layout } from "./components";

declare function setHumidRenderer(
  fn: (json: string, baseUrl: string, path: string) => string,
): void;

// Renders the tree application.tsx passes to start, so the browser
// hydrates it. Without a window, createApp neither listens nor mounts.
setHumidRenderer((json, baseUrl, path) => {
  const initialState = JSON.parse(json);
  const { Provider, Outlet, ujs } = createApp({
    baseUrl,
    initialPage: initialState,
    path,
    buildVisitAndRemote,
    mapping: pageIdentifierToPageComponent,
  });

  return renderToString(
    <Provider>
      <Layout onClick={ujs.onClick} onSubmit={ujs.onSubmit}>
        <Outlet />
      </Layout>
    </Provider>,
  );
});
