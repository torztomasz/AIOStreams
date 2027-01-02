const OPEN = ':is([role=dialog], [role=alertdialog])[data-state=open]';
const CLOSE = ':scope > :is(.UI-Drawer__close, .UI-Modal__close)';
const MARK = 'data-system-close';

/** The sheet on top whose close button the system draws in place of its own, which a stylesheet hides. */
export function handOverClose(): HTMLElement | null {
  const open = [...document.querySelectorAll<HTMLElement>(OPEN)];
  const top = open.at(-1);
  // Its own shows again beneath another.
  for (const sheet of open)
    sheet.toggleAttribute(MARK, sheet === top && reachesCorner(sheet));
  return top?.hasAttribute(MARK) ? top : null;
}

export function takeBackClose(): void {
  for (const sheet of document.querySelectorAll(`[${MARK}]`))
    sheet.removeAttribute(MARK);
}

export function closeSheet(): void {
  document
    .querySelector(`[${MARK}]${OPEN}`)
    ?.querySelector<HTMLElement>(CLOSE)
    ?.click();
}

/** The system's stands in a corner of the screen; a dialog has its own inside its box. */
function reachesCorner(sheet: HTMLElement): boolean {
  const close = sheet.querySelector<HTMLElement>(CLOSE);
  if (!close) return false;
  // Where it comes to rest, as it may still be sliding in.
  let left = 0;
  let top = 0;
  for (
    let el: Element | null = sheet;
    el instanceof HTMLElement;
    el = el.offsetParent
  ) {
    left += el.offsetLeft;
    top += el.offsetTop;
  }
  const atEnd =
    close.offsetLeft + close.offsetWidth / 2 > sheet.offsetWidth / 2;
  return (
    top < 1 &&
    (atEnd ? left + sheet.offsetWidth > window.innerWidth - 1 : left < 1)
  );
}
