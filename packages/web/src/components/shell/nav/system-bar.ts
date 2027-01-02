import React from 'react';
import { t } from '@lingui/core/macro';
import type { SidebarItem } from '@aiostreams/ui/shared/sidebar';
import type { Host, NavBar, NavPlace } from '@/lib/hosts';
import { useOwnAvatar } from '@/lib/jellyfin/history';
import { useServerInfo } from '@/lib/jellyfin/server-info';
import { serverAddress } from '@/lib/jellyfin/servers';
import { useSession } from '@/lib/jellyfin/session';
import { useLive } from '@/lib/live-value';
import { useDownloadProgress } from './account';
import { columnTop, systemBack } from './column';

/** As many as the system's bar takes beside the account's before it folds the rest away. */
const MOST_TABS = 4;

/**
 * Has the system's bar stand in for the page's, which stays underneath unseen:
 * a stylesheet picks the tabs from its items, and what opens over it shows
 * when the system's has to go.
 */
export function useSystemBar(
  system: Host['navBar'],
  nav: React.RefObject<HTMLElement | null>,
  {
    items,
    places,
    menuItems,
    named,
    shown,
  }: {
    items: SidebarItem[];
    places: SidebarItem[];
    menuItems: SidebarItem[];
    named: boolean;
    shown: boolean;
  }
) {
  const { client, user } = useSession();
  const info = useServerInfo();
  const avatar = useOwnAvatar();
  const progress = useDownloadProgress();
  const { uncovered, onBar, back } = usePageBar(nav, !!system);

  const tabs = items
    .filter(({ id }) => onBar?.includes(id!))
    .slice(0, MOST_TABS);
  const pages = places.filter(
    (place) => !tabs.some((tab) => tab.id === place.id)
  );
  const menu = [pages, menuItems];
  const isCurrent = (item: SidebarItem) => item.isCurrent;
  const bar: NavBar = {
    shown: shown && uncovered,
    rtl: document.documentElement.dir === 'rtl',
    named,
    current:
      tabs.find(isCurrent)?.id ??
      (menu.flat().some(isCurrent) ? 'account' : null),
    tabs: tabs.map(place),
    back,
    account: {
      tab: { id: 'account', name: t`You` },
      user: user.Name ?? t`You`,
      server: info.name ?? serverAddress(client.base),
      avatar,
      progress: progress === null ? null : Math.round(progress * 100) / 100,
      accent: accent(),
      menu: menu.map((group) => group.map(place)),
    },
  };

  const told = JSON.stringify(bar);
  React.useEffect(() => {
    if (onBar) system?.show(JSON.parse(told));
  }, [system, told, onBar]);
  React.useEffect(() => () => system?.show(null), [system]);

  const all = React.useRef<SidebarItem[]>([]);
  all.current = [...items, ...menuItems];
  React.useEffect(
    () =>
      system?.onGo((id) => {
        // A menu open in the page hears of no tap the system takes.
        document.body.dispatchEvent(
          new PointerEvent('pointerdown', { bubbles: true })
        );
        if (id === 'back') return systemBack.get()?.press();
        const item = all.current.find((item) => item.id === id);
        (item?.onClick as (() => void) | undefined)?.();
      }),
    [system]
  );
}

const place = ({ id, name }: SidebarItem): NavPlace => ({
  id: id!,
  name: name!,
});

const accent = () =>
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
  /** The items a stylesheet leaves on it. */
  onBar: string[] | null;
  back: NavBar['back'];
}

/** How the page's own bar and Back stand under the system's. */
function usePageBar(
  nav: React.RefObject<HTMLElement | null>,
  on: boolean
): PageBar {
  const [state, setState] = React.useState<PageBar>({
    uncovered: true,
    onBar: null,
    back: null,
  });
  const look = React.useRef(() => {});
  const back = useLive(systemBack);
  React.useEffect(() => {
    if (!on) return;
    const see = () => {
      // Back's own is in here too.
      const surface = nav.current?.querySelector<HTMLElement>(
        ':scope > .glass-surface'
      );
      if (!surface) return;
      const next = {
        uncovered: isUncovered(surface),
        onBar: shownIn(surface),
        back: backIn(surface.parentElement!),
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
    look.current = soon;
    soon();
    const observer = new MutationObserver(soon);
    // What covers it mounts beside the app, or hides the shell it is in.
    observer.observe(document.body, { childList: true });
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
      look.current = () => {};
      cancelAnimationFrame(frame);
      clearTimeout(settled);
      observer.disconnect();
      window.removeEventListener('resize', soon);
    };
  }, [nav, on]);
  const column = useLive(columnTop);
  React.useEffect(() => look.current(), [back, column]);
  return state;
}

function isUncovered(surface: HTMLElement): boolean {
  const { left, top, width, height } = surface.getBoundingClientRect();
  surface.style.pointerEvents = 'auto';
  const hit = document.elementFromPoint(left + width / 2, top + height / 2);
  surface.style.pointerEvents = '';
  // Off the screen, which it may be sliding in from, nothing is hit.
  return !hit || surface.contains(hit);
}

function backIn(nav: HTMLElement): NavBar['back'] {
  const back = systemBack.get();
  if (!back || !isUncovered(back.spot)) return null;
  const { left, top, width, height } = back.spot.getBoundingClientRect();
  return {
    name: back.name,
    x: left + width / 2,
    y: top + height / 2,
    inColumn: nav.contains(back.spot),
  };
}

const shownIn = (surface: HTMLElement) =>
  [...surface.querySelectorAll<HTMLElement>('[data-ui="mobile-nav-item"]')]
    .filter((item) => getComputedStyle(item).display !== 'none')
    .map((item) => item.dataset.name!);
