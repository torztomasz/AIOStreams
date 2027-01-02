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
import { GlassSurface } from '@/components/shell/glass-surface';
import { columnTop, systemBack } from '@/components/shell/nav/column';
import { useSystemNav } from '@/components/shell/nav/use-system-nav';

/** In the bar column where there is one, else where it's put. */
export function BackButton({
  fallback,
  className,
  stays = false,
}: {
  fallback: string;
  className?: string;
  /** It doesn't scroll with the page, so the system can draw it. */
  stays?: boolean;
}) {
  const column = useLive(columnTop);
  const shown = usePageShown();
  const system = !!useSystemNav() && (stays || !!column);
  const spot = React.useRef<HTMLDivElement>(null);
  const press = () => {
    if (!slideBack()) goBackInApp(fallback);
  };
  const pressed = React.useRef(press);
  pressed.current = press;
  React.useEffect(() => {
    if (!system || !shown || !spot.current) return;
    const back = {
      spot: spot.current,
      name: t`Back`,
      press: () => pressed.current(),
    };
    systemBack.set(back);
    return () => {
      // The next page's may be there by now.
      if (systemBack.get() === back) systemBack.set(null);
    };
  }, [system, shown, column]);
  if (system) {
    const room = (
      <div
        ref={spot}
        aria-hidden
        data-ui="back-button"
        className={cn(
          'pointer-events-none size-11 flex-none rounded-full',
          !column && className
        )}
      />
    );
    if (!column) return room;
    return shown ? createPortal(room, column) : null;
  }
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

/** For pages that leave going back to the system's gesture, but on a phone that folds, where every pose has the button. */
export function FoldingBack({ fallback }: { fallback: string }) {
  return (
    useFoldingPhone() && (
      <BackButton
        stays
        fallback={fallback}
        className="fixed start-4 top-[calc(0.5rem+env(safe-area-inset-top))] z-40"
      />
    )
  );
}
