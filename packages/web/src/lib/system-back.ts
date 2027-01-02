import { createLive } from '@/lib/live-value';

/** The open page's Back where the system draws it. */
export const systemBack = createLive<{
  name: string;
  press: () => void;
} | null>(null);
