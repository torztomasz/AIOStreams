import React from 'react';
import { t } from '@lingui/core/macro';
import type { SidebarItem } from '@aiostreams/ui/shared/sidebar';
import {
  currentHost,
  type Host,
  type NavBar,
  type NavPlace,
} from '@/lib/hosts';
import { useOwnAvatar } from '@/lib/jellyfin/history';
import { useServerInfo } from '@/lib/jellyfin/server-info';
import { serverAddress } from '@/lib/jellyfin/servers';
import { useSession } from '@/lib/jellyfin/session';
import { useLive } from '@/lib/live-value';
import { useParty } from '@/lib/party/party';
import { settings, useSetting } from '@/lib/settings';
import { useDownloadProgress } from './account';
import { overlayOpen } from '@/lib/input/focus';
import { systemBack } from '@/lib/system-back';
import { closeSheet, handOverClose, takeBackClose } from './system-close';

const OPEN_MENU = ':is([role=menu], [role=listbox])[data-state=open]';

/** As many as the system's bar takes beside the account's before it folds the rest away. */
const MOST_TABS = 4;

/**
 * Has the system's bar stand in for the page's, which stays underneath unseen:
 * a stylesheet picks the tabs and the menu's pages from its items, and what opens over it shows
 * when the system's has to go.
 */
export function useSystemBar(
  system: Host['navBar'],
  nav: React.RefObject<HTMLElement | null>,
  {
    items,
    places,
    menuItems,
  }: {
    items: SidebarItem[];
    places: SidebarItem[];
    menuItems: SidebarItem[];
  }
) {
  const { client, user } = useSession();
  const info = useServerInfo();
  const avatar = useOwnAvatar();
  const progress = useDownloadProgress();
  const back = useLive(systemBack);
  const inParty = !!useParty();
  const { uncovered, closes, onBar, inMenu, accent } = usePageBar(
    nav,
    !!system
  );

  const tabs = items
    .filter(({ id }) => onBar?.includes(id!))
    .slice(0, MOST_TABS);
  const pages = places.filter(
    ({ id }) =>
      !tabs.some((tab) => tab.id === id) &&
      // One the bar has no room for is in neither otherwise.
      (inMenu.includes(id!) || onBar?.includes(id!))
  );
  const menu = [pages, menuItems];
  const bar: NavBar = {
    shown: uncovered,
    rtl: document.documentElement.dir === 'rtl',
    current:
      [...tabs, ...menu.flat()].find((item) => item.isCurrent)?.id ?? null,
    tabs: tabs.map(place),
    back: uncovered && back ? back.name : null,
    closes,
    account: {
      tab: { id: 'account', name: t`You`, sheet: true },
      user: user.Name ?? t`You`,
      server: info.name ?? serverAddress(client.base),
      avatar,
      progress: progress === null ? null : Math.round(progress * 100) / 100,
      accent,
      menu: menu.map((group) =>
        group.map(place).map((place) =>
          // As Apple's menus mark what asks for more before it's done.
          place.id === 'switch-user' || (place.id === 'party' && !inParty)
            ? { ...place, name: `${place.name}…` }
            : place
        )
      ),
    },
  };

  const told = JSON.stringify(bar);
  React.useEffect(() => {
    if (onBar) system?.show(JSON.parse(told));
  }, [system, told, onBar]);
  React.useEffect(() => {
    // The app opens with the bar it last had.
    if (!system) currentHost().navBar?.show(null);
    return () => system?.show(null);
  }, [system]);

  const all = React.useRef<SidebarItem[]>([]);
  all.current = [...items, ...menuItems];
  React.useEffect(
    () =>
      system?.onGo((id) => {
        // A tap beside a menu only puts the menu away, here and for Back.
        if (id === 'close' && !document.querySelector(OPEN_MENU))
          return closeSheet();
        const covered = overlayOpen();
        // A menu open in the page hears of no tap the system takes.
        document.body.dispatchEvent(
          new PointerEvent('pointerdown', { bubbles: true })
        );
        if (id === 'back')
          return covered ? undefined : systemBack.get()?.press();
        const item = all.current.find((item) => item.id === id);
        (item?.onClick as (() => void) | undefined)?.();
      }),
    [system]
  );
}

const place = ({ id, name, isCurrent }: SidebarItem): NavPlace => ({
  id: id!,
  name: name!,
  sheet: isCurrent === undefined,
});

const accentNow = () =>
  getComputedStyle(document.documentElement)
    .getPropertyValue('--color-brand-500')
    .trim()
    .split(/\s+/)
    .map(Number);

/** What slides in or out is in place by then. */
const SETTLED_MS = 450;

interface PageBar {
  /** Whether a tap on it would reach it. */
  uncovered: boolean;
  /** Whether a sheet over it leaves its close button to the system. */
  closes: boolean;
  /** The items a stylesheet leaves on it. */
  onBar: string[] | null;
  /** The pages it leaves in the menu. */
  inMenu: string[];
  /** As the theme has it now. */
  accent: number[];
}

/** How the page's own bar stands under the system's. */
function usePageBar(
  nav: React.RefObject<HTMLElement | null>,
  on: boolean
): PageBar {
  const [state, setState] = React.useState<PageBar>({
    uncovered: true,
    closes: false,
    onBar: null,
    inMenu: [],
    accent: accentNow(),
  });
  // Each rewrites a style that is there already, which nothing below hears of.
  const [colors] = useSetting(settings.theme.colors);
  const [customCss] = useSetting(settings.theme.customCss);
  React.useEffect(() => {
    if (!on) return;
    const see = () => {
      const surface = nav.current?.querySelector<HTMLElement>(
        ':scope > .glass-surface'
      );
      if (!surface) return;
      const sheet = handOverClose();
      // It starts to leave before it is gone.
      if (sheet) observer.observe(sheet, { attributeFilter: ['data-state'] });
      const next = {
        uncovered: isUncovered(surface),
        closes: !!sheet,
        onBar: shownIn(surface, 'mobile-nav-item'),
        inMenu: shownIn(surface, 'account-menu-page'),
        accent: accentNow(),
      };
      setState((was) =>
        JSON.stringify(was) === JSON.stringify(next) ? was : next
      );
    };
    let frame = 0;
    let settled: ReturnType<typeof setTimeout>;
    const soon = () => {
      cancelAnimationFrame(frame);
      clearTimeout(settled);
      frame = requestAnimationFrame(see);
      settled = setTimeout(see, SETTLED_MS);
    };
    soon();
    const observer = new MutationObserver(soon);
    // What covers it mounts beside the app, or hides the shell it is in.
    observer.observe(document.body, { childList: true });
    // A page that comes late to it, such as Live TV, can change which a stylesheet shows.
    const surface = nav.current?.querySelector(':scope > .glass-surface');
    if (surface) observer.observe(surface, { childList: true });
    const shell = nav.current?.closest('[data-ui="shell"]');
    if (shell) observer.observe(shell, { attributes: true });
    if (shell?.parentElement)
      observer.observe(shell.parentElement, { childList: true });
    observer.observe(document.head, {
      childList: true,
      characterData: true,
      subtree: true,
    });
    window.addEventListener('resize', soon);
    return () => {
      cancelAnimationFrame(frame);
      clearTimeout(settled);
      observer.disconnect();
      takeBackClose();
      window.removeEventListener('resize', soon);
    };
  }, [nav, on, colors, customCss]);
  return state;
}

function isUncovered(surface: HTMLElement): boolean {
  const { left, top, width, height } = surface.getBoundingClientRect();
  surface.style.pointerEvents = 'auto';
  const hit = document.elementFromPoint(left + width / 2, top + height / 2);
  surface.style.pointerEvents = '';
  // The splash is about to give way, and the system's bar stands over it already.
  return surface.contains(hit) || !!hit?.closest('#splash');
}

const shownIn = (surface: HTMLElement, part: string) =>
  [...surface.querySelectorAll<HTMLElement>(`[data-ui="${part}"]`)]
    .filter((item) => getComputedStyle(item).display !== 'none')
    .map((item) => item.dataset.name!);
