import * as React from 'react';
import { useMediaQuery } from '@aiostreams/ui/hooks/media-query';
import { currentHost, type Host } from '@/lib/hosts';
import { tvLayout, useTouchScreen } from '@/lib/device';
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

/** Whether the app with the system's bar has no Back around the page: only the sidebar and the top bar of a wide screen have one. */
export function usePageNeedsBack(): boolean {
  const wide = useMediaQuery('(min-width: 1024px)');
  const touch = useTouchScreen();
  const [touchNavigation] = useSetting(settings.interface.touchNavigation);
  return (
    !!currentHost().navBar &&
    !tvLayout() &&
    (!wide || (touch && touchNavigation !== 'top'))
  );
}

/** The system's bar, at any width. It is always glass: none where the app's own colour is set for bars, nor in the TV's layout. */
export function useSystemBarAllowed(): Host['navBar'] {
  const [look] = useSetting(settings.theme.glassSurface);
  return look === 'solid' || tvLayout() ? undefined : currentHost().navBar;
}

/** For screens outside the shell: the app opens with the bar it last had, whoever it was for. */
export function NoSystemBar(): null {
  React.useEffect(() => currentHost().navBar?.show(null), []);
  return null;
}
