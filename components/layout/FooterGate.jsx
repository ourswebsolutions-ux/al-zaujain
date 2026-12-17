'use client';

import { usePathname } from 'next/navigation';

// Pages that hold the profile form end with the form, as the app's form screen does: no footer below it.
const FORM_PAGES = [/^\/submit-profile\/?$/, /^\/manage\/[^/]+\/edit\/?$/];

export function FooterGate({ children }) {
  const pathname = usePathname() ?? '';
  return FORM_PAGES.some((page) => page.test(pathname)) ? null : children;
}
