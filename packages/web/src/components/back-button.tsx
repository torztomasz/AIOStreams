import React from 'react';
import { createPortal } from 'react-dom';
import { t } from '@lingui/core/macro';
import { LuArrowLeft } from 'react-icons/lu';
import { cn } from '@aiostreams/ui/core/styling';
import { useFoldingPhone } from '@/lib/fold';
import { goBackInApp } from '@/lib/paths';
import { slideBack } from '@/lib/hosts/shell/back-slide';
import { useLive } from '@/lib/live-value';
import { usePageShown } from '@/lib/page-shown';
import { systemBack } from '@/lib/system-back';
import { GlassSurface } from '@/components/shell/glass-surface';
import { columnTop } from '@/components/shell/nav/column';
import {
  useRailInPlace,
  useSystemNav,
} from '@/components/shell/nav/use-system-nav';

/** In the bar column where there is one, else where it's put. */
export function BackButton({
  fallback,
  className,
  onPress,
}: {
  fallback: string;
  className?: string;
  /** In place of going back. */
  onPress?: () => void;
}) {
  const column = useLive(columnTop);
  const shown = usePageShown();
  const system = !!useSystemNav();
  const press = () => {
    if (onPress) onPress();
    else if (!slideBack()) goBackInApp(fallback);
  };
  const pressed = React.useRef(press);
  pressed.current = press;
  // Before paint, so the two never show without each other.
  React.useLayoutEffect(() => {
    if (!system || !shown) return;
    const back = {
      name: t`Back`,
      press: () => pressed.current(),
    };
    systemBack.set(back);
    return () => {
      // The next page's may be there by now.
      if (systemBack.get() === back) systemBack.set(null);
    };
  }, [system, shown]);
  if (system) return <span hidden data-system-back />;
  const button = (
    <GlassSurface
      data-ui="back-button"
      className={cn(
        'flex-none rounded-full',
        column ? 'pointer-events-auto' : className
      )}
    >
      <button
        type="button"
        aria-label={t`Back`}
        className={cn(
          'flex items-center justify-center rounded-full text-xl text-white/80 transition-colors hover:bg-white/10 hover:text-white',
          column ? 'size-11' : 'size-10'
        )}
        onClick={press}
      >
        <LuArrowLeft className="rtl:-scale-x-100" />
      </button>
    </GlassSurface>
  );
  if (!column) return button;
  // A page kept behind another would leave its own there too.
  return shown ? createPortal(button, column) : null;
}

/** For pages that leave going back to a gesture: shown where the system draws it, by the rail that takes its bar's place, and on a phone that folds, in every pose. */
export function PageBack({ fallback }: { fallback: string }) {
  const folds = useFoldingPhone();
  const system = useSystemNav();
  const rail = useRailInPlace();
  return (
    (folds || system || rail) && (
      <BackButton
        fallback={fallback}
        // On a wide screen where the page begins, past the rail or beneath the corner's button.
        className="fixed start-4 top-[calc(0.5rem+env(safe-area-inset-top)+var(--top-bar,0px))] z-40 lg:start-auto"
      />
    )
  );
}
