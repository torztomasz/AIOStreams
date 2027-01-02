import { createLive } from '@/lib/live-value';

/** The top of the bar column, under the status bar, while there is one: where Back stands. */
export const columnTop = createLive<HTMLElement | null>(null);

/** The open page's Back where the system draws it: the room kept for it, and what it does. */
export const systemBack = createLive<{
  spot: HTMLElement;
  name: string;
  press: () => void;
} | null>(null);
