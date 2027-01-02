import { currentHost, type Host } from '@/lib/hosts';
import { settings, useSetting } from '@/lib/settings';

/** The system's bar and Back, which are always glass: none where the app's own colour is set for them. */
export function useSystemNav(): Host['navBar'] {
  const [look] = useSetting(settings.theme.glassSurface);
  return look === 'solid' ? undefined : currentHost().navBar;
}
