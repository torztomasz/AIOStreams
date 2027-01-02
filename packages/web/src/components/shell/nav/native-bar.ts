import React from 'react';
import { appBridge } from '@/lib/hosts/shell/bridge';

interface Tab {
  id: string;
  name: string;
  isCurrent: boolean;
  /** None for the account's, which opens its menu in the page. */
  onClick?: () => void;
}

/**
 * Has the app draw the bar where it can: it gets the tabs, which is current and
 * whether anything covers them, and answers with the one tapped.
 */
export function useNativeBar(
  nav: React.RefObject<HTMLElement | null>,
  tabs: Tab[],
  shown: boolean
): boolean {
  const bridge = appBridge();
  const on = !!bridge?.nativeNav;
  const uncovered = useUncovered(nav, on && shown);
  const now = React.useRef(tabs);
  now.current = tabs;

  const told = JSON.stringify({
    type: 'nav-bar',
    shown: shown && uncovered,
    current: tabs.find((tab) => tab.isCurrent)?.id ?? null,
    tabs: tabs.map(({ id, name }) => ({ id, name })),
  });
  React.useEffect(() => {
    if (on) bridge?.send(JSON.parse(told));
  }, [bridge, on, told]);
  // Signing out takes the bar's page away.
  React.useEffect(() => {
    if (!on) return;
    return () => bridge?.send({ type: 'nav-bar', shown: false });
  }, [bridge, on]);

  React.useEffect(() => {
    if (!on) return;
    return bridge?.subscribe((m) => {
      if (m.type !== 'nav-tab') return;
      const menu = nav.current?.querySelector<HTMLElement>(
        '[aria-haspopup="menu"]'
      );
      const tab = now.current.find(({ id }) => id === m.id);
      const isOpen = menu?.getAttribute('aria-expanded') === 'true';
      // The page sees no tap outside its menu when the app takes it.
      if (isOpen || !tab?.onClick)
        menu?.dispatchEvent(
          new PointerEvent('pointerdown', { button: 0, bubbles: true })
        );
      tab?.onClick?.();
    });
  }, [bridge, nav, on]);
  return on;
}

/** Whether a tap on the bar would reach it: dialogs, sheets and the player lie over it in the page, never in the app. */
function useUncovered(
  nav: React.RefObject<HTMLElement | null>,
  on: boolean
): boolean {
  const [uncovered, setUncovered] = React.useState(true);
  React.useEffect(() => {
    if (!on) return;
    let frame = 0;
    const check = () => {
      frame = 0;
      const bar = nav.current?.querySelector<HTMLElement>('.glass-surface');
      if (!bar) return;
      const { left, top, width, height } = bar.getBoundingClientRect();
      bar.style.pointerEvents = 'auto';
      const hit = document.elementFromPoint(left + width / 2, top + height / 2);
      bar.style.pointerEvents = '';
      // Nothing is hit off the screen, which it may still be sliding in from.
      setUncovered(!hit || bar.contains(hit));
    };
    const soon = () => (frame ||= requestAnimationFrame(check));
    soon();
    const observer = new MutationObserver(soon);
    // What covers it mounts beside the app, or hides the shell it is in.
    observer.observe(document.body, { childList: true });
    const shell = nav.current?.closest('[data-ui="shell"]');
    if (shell) observer.observe(shell, { attributes: true });
    if (shell?.parentElement)
      observer.observe(shell.parentElement, { childList: true });
    window.addEventListener('resize', soon);
    return () => {
      cancelAnimationFrame(frame);
      observer.disconnect();
      window.removeEventListener('resize', soon);
    };
  }, [nav, on]);
  return uncovered;
}
