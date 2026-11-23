'use client';

import { useEffect, useState } from 'react';
import { usePathname } from 'next/navigation';
import { FaArrowRight, FaBars, FaChevronDown, FaXmark } from 'react-icons/fa6';
import Link from 'next/link';
import { AnnouncementBar } from './AnnouncementBar';
import { Brand } from './Brand';
import { useT } from '@/components/i18n/LanguageProvider';
import { LanguageSwitch } from '@/components/i18n/LanguageSwitch';
import { Arrow, ButtonLink } from '@/components/ui/Button';

// The main menu, as the bureau set it out. Sign Up and Login show only to visitors who are not signed in.
// The mobile app's side menu (mobile-app/lib/screens/home_header.dart) has the same items.
export const PROPOSAL_LINKS = [
  { href: '/proposals/pakistan', label: 'Pakistani Proposals' },
  { href: '/proposals/europe', label: 'European Proposals' },
  { href: '/proposals/gulf', label: 'Gulf Countries Proposals' },
  { href: '/proposals?second=wife', label: 'Second Wife Proposals' },
  { href: '/proposals?second=seeking', label: 'Second Marriage Proposals' },
];
const NAV = [
  { href: '/', label: 'Home' },
  { href: '/register', label: 'Sign Up', guest: true },
  { href: '/login', label: 'Login', guest: true },
  { href: '/submit-profile', label: 'Submit Profile' },
  { href: '/packages', label: 'Packages & Fees Plan' },
  { href: '/proposals', label: 'Proposals', children: PROPOSAL_LINKS },
  { href: '/#registration', label: 'Registration & FBR' },
];

const navLink = "relative whitespace-nowrap py-2 text-xs font-medium max-[1440px]:text-[11.5px] max-[1380px]:text-[11px] capitalize leading-[18px] no-underline transition-colors duration-200 after:absolute after:inset-x-0 after:bottom-0 after:h-0.5 after:origin-left rtl:after:origin-right after:scale-x-0 after:bg-gold after:transition-transform after:duration-200 after:content-[''] hover:text-[#9b712b] hover:after:scale-x-100 focus-visible:text-[#9b712b] focus-visible:after:scale-x-100";

export function Header({ phone, phoneIntl, user, unread = 0, announcements = [] }) {
  const t = useT();
  const [open, setOpen] = useState(false);
  const pathname = usePathname();
  // The phone menu closes when the page changes or Escape is pressed.
  useEffect(() => { setOpen(false); }, [pathname]);
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (event) => { if (event.key === 'Escape') setOpen(false); };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open]);
  const nav = NAV.filter((item) => !(item.guest && user));
  const accountHref = user ? (user.role === 'admin' ? '/admin' : user.role === 'consultant' ? '/consultant' : '/dashboard') : null;
  const accountButton = 'gap-5! px-[17px]! py-[11px]! whitespace-nowrap max-m:gap-1.5! max-m:rounded-full! max-m:px-3.5! max-m:py-2! max-m:text-[11.5px]! max-m:leading-4!';

  return (
    <>
      <div className="flex items-center justify-between gap-[15px] bg-navy px-[4.5%] py-2.5 text-[10px] leading-[15px] text-white max-m:gap-2.5 max-m:px-[5%] max-m:py-[9px] max-m:text-[8px] max-m:leading-3">
        <AnnouncementBar messages={announcements} />
        <a href={`tel:${phoneIntl}`} className="shrink-0 text-champagne no-underline">{t('Need help?')} <span dir="ltr">{phone}</span></a>
      </div>

      <div className="relative z-20 flex items-center justify-between gap-5 border-b border-[#e9e9e5] bg-white px-[4.5%] py-5 max-m:gap-2 max-m:px-4 max-m:py-3">
        <Brand className="min-w-0" />
        <nav aria-label={t('Main navigation')} className="flex gap-[11px] max-[1440px]:gap-[8px] max-[1380px]:gap-[6px] max-n:hidden">
          {nav.map((item) => item.children ? (
            <div key={item.href} className="group relative flex items-center">
              <Link href={item.href} className={`${navLink} inline-flex items-center gap-1`}>{t(item.label)} <FaChevronDown aria-hidden="true" className="text-[8px] transition-transform duration-200 group-hover:rotate-180" /></Link>
              <div className="invisible absolute start-0 top-full z-30 min-w-60 translate-y-1 rounded-xl border border-line bg-white p-2 opacity-0 shadow-[0_12px_30px_#03223f18] transition duration-200 group-focus-within:visible group-focus-within:translate-y-0 group-focus-within:opacity-100 group-hover:visible group-hover:translate-y-0 group-hover:opacity-100">
                {item.children.map((child) => (
                  <Link key={child.href} href={child.href} className="block whitespace-nowrap rounded-lg px-3 py-2 text-xs font-medium capitalize no-underline hover:bg-cream hover:text-[#90691f]">
                    {t(child.label)}
                  </Link>
                ))}
              </div>
            </div>
          ) : (
            <Link key={item.href} href={item.href} className={navLink}>{t(item.label)}</Link>
          ))}
        </nav>
        <div className="flex shrink-0 items-center gap-5 max-n:gap-3 max-m:gap-2">
          <LanguageSwitch className="text-navy max-m:hidden" />
          {user ? (
            <>
              {unread > 0 && (
                <Link href="/messages" className="grid size-6 place-items-center rounded-full bg-gold text-[10px] font-bold text-dark no-underline" aria-label={t('{count} unread messages', { count: unread })}>
                  {unread}
                </Link>
              )}
              <ButtonLink href={accountHref} size="md" className={accountButton}>
                {t(user.role === 'admin' ? 'Admin' : 'Dashboard')} <span className="max-m:hidden"><Arrow /></span>
              </ButtonLink>
            </>
          ) : (
            <>
              <ButtonLink href="/register" size="md" className={accountButton}>
                <span className="max-m:hidden">{t('Register now')}</span><span className="m:hidden">{t('Register')}</span> <span className="max-m:hidden"><Arrow /></span>
              </ButtonLink>
            </>
          )}
          <button
            type="button"
            onClick={() => setOpen(!open)}
            aria-expanded={open}
            aria-controls="mobile-navigation"
            aria-label={t(open ? 'Close navigation' : 'Open navigation')}
            className="hidden size-10 cursor-pointer place-items-center rounded-full text-[20px] text-navy transition-colors hover:bg-cream max-n:grid"
          >
            {open ? <FaXmark aria-hidden="true" /> : <FaBars aria-hidden="true" />}
          </button>
        </div>
      </div>

      {open && (
        <nav id="mobile-navigation" aria-label={t('Mobile navigation')} className="relative z-20 border-b border-[#e9e9e5] bg-white px-4 pb-5 pt-2 shadow-[0_14px_30px_#03223f14] n:hidden">
          <ul className="grid">
            {nav.map((item) => (
              <li key={item.href} className="border-b border-[#f0ece2] last:border-0">
                <Link href={item.href} onClick={() => setOpen(false)} className="flex min-h-12 items-center justify-between px-1 text-[15px] font-medium capitalize text-navy no-underline hover:text-[#90691f]">
                  {t(item.label)} <FaArrowRight aria-hidden="true" className="text-[11px] text-[#c9b48a] rtl:-scale-x-100" />
                </Link>
                {item.children && (
                  <ul className="mb-2 ms-3 grid border-s-2 border-[#efe4cc] ps-3">
                    {item.children.map((child) => (
                      <li key={child.href}>
                        <Link href={child.href} onClick={() => setOpen(false)} className="flex min-h-10 items-center text-[14px] capitalize text-[#47566a] no-underline hover:text-[#90691f]">{t(child.label)}</Link>
                      </li>
                    ))}
                  </ul>
                )}
              </li>
            ))}
          </ul>
          <div className="mt-4 flex items-center justify-between gap-3 rounded-xl bg-cream px-4 py-3">
            <span className="text-[13px] font-semibold text-navy">{t('Language')}</span>
            <LanguageSwitch className="text-navy" />
          </div>
        </nav>
      )}
    </>
  );
}
