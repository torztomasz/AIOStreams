import * as React from 'react';
import { useMediaQuery } from '@aiostreams/ui/hooks/media-query';
import { currentHost, type Host } from '@/lib/hosts';
import { useTouchScreen } from '@/lib/device';
import { settings, useSetting } from '@/lib/settings';

/** The system's bar and Back, where the page would have its own bar rather than a sidebar. */
export function useSystemNav(): Host['navBar'] {
  const bar = useSystemBarAllowed();
  const wide = useMediaQuery('(min-width: 1024px)');
  const touch = useTouchScreen();
  const [touchNavigation] = useSetting(settings.interface.touchNavigation);
  const [desktopNavigation] = useSetting(settings.interface.desktopNavigation);
  const isBar = (touch ? touchNavigation : desktopNavigation) === 'bar';
  return wide && !isBar ? undefined : bar;
}

/** Whether a wide screen has the rail where a narrow one has the system's bar. The sidebar and the top bar have a Back of their own; the rail has none. */
export function useRailInPlace(): boolean {
  const bar = useSystemBarAllowed();
  const shown = useSystemNav();
  const touch = useTouchScreen();
  const [touchNavigation] = useSetting(settings.interface.touchNavigation);
  return !!bar && !shown && touch && touchNavigation === 'rail';
}

/** The system's bar, at any width. It is always glass: none where the app's own colour is set for bars. */
export function useSystemBarAllowed(): Host['navBar'] {
  const [look] = useSetting(settings.theme.glassSurface);
  return look === 'solid' ? undefined : currentHost().navBar;
}

/** For screens outside the shell: the app opens with the bar it last had, whoever it was for. */
export function NoSystemBar(): null {
  React.useEffect(() => currentHost().navBar?.show(null), []);
  return null;
}
