import { createApp } from "@thoughtbot/superglue";
import { pageIdentifierToPageComponent } from "./page_to_page_mapping";
import { renderToString } from "react-dom/server";
import { Layout } from "./components";

declare function setHumidRenderer(
  fn: (json: string, baseUrl: string, path: string) => string,
): void;

// Renders the same tree as the Turbo navigator, so the browser hydrates it.
setHumidRenderer((json, baseUrl, path) => {
  const initialState = JSON.parse(json);
  const { Provider, Outlet, ujs } = createApp({
    baseUrl,
    initialPage: initialState,
    path,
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
