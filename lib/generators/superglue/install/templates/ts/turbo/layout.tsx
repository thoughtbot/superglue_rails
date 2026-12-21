import type { TurboLayoutProps } from '@thoughtbot/superglue/turbo'
import { useAppFlash } from '@javascript/flash'

/**
 * Wraps every Superglue page. `ujs` handles data-sg-remote links, forms and
 * submit buttons inside the element that gets its handlers.
 */
export const Layout = ({children, ujs}: TurboLayoutProps) => {
  const flash = useAppFlash()

  return (
    <div onClick={ujs.onClick} onSubmit={ujs.onSubmit}>
      {flash.success && <p>{flash.success}</p>}
      {flash.notice && <p>{flash.notice}</p>}
      {flash.error && <p>{flash.error}</p>}

      {children}
    </div>
  )
}
