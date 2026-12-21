import type { ApplicationRemote } from "@thoughtbot/superglue";
import type { BuildRemote } from "@thoughtbot/superglue/turbo";

/**
 * Wraps Superglue's `remote`. data-sg-remote links and forms, and your page
 * components through the NavigationContext, use what this returns.
 *
 * Visits need no wrapper: Turbo owns navigation, its progress bar and its
 * errors.
 */
export const buildRemote: BuildRemote = ({ remote }) => {
  const appRemote: ApplicationRemote = (path, { dataset, ...options } = {}) => {
    /**
     * You can make use of `dataset` to add custom UJS options.
     * If you are implementing a progress bar, you can selectively
     * hide it for some links. For example:
     *
     * ```
     * <a href="/posts?props_at=data.header" data-sg-remote data-sg-hide-progress>
     *   Click me
     * </a>
     * ```
     *
     * This would be available as `sgHideProgress` on the dataset
     */
    return remote(path, options).then((result) => {
      if (result.hasError) {
        const { response } = result;

        if (response.status >= 400 && response.status < 500) {
          window.location.href = "/400.html";
        } else if (response.status >= 500) {
          window.location.href = "/500.html";
        }
      }

      return result;
    });
  };

  return appRemote;
};
