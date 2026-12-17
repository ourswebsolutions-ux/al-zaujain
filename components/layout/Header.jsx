'use client';

import { useEffect, useState, useTransition } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { FaBars, FaChevronDown, FaXmark } from 'react-icons/fa6';
import { LuAward, LuBadgeCheck, LuBot, LuChevronDown, LuFileUser, LuHeartHandshake, LuHouse, LuLanguages, LuPhone, LuSettings, LuUserPlus, LuUsers, LuWallet } from 'react-icons/lu';
import Link from 'next/link';
import { AnnouncementBar } from './AnnouncementBar';
import { OPEN_ASSISTANT } from './Assistant';
import { Brand } from './Brand';
import { useLang, useT } from '@/components/i18n/LanguageProvider';
import { LanguageSwitch } from '@/components/i18n/LanguageSwitch';
import { Arrow, ButtonLink } from '@/components/ui/Button';
import { LANG_COOKIE } from '@/lib/i18n/core.js';

// The main menu, in the order the bureau set it out. The mobile app's side menu
// (mobile-app/lib/screens/home_header.dart) has the same items in the same order.
export const PROPOSAL_LINKS = [
  { href: '/proposals/pakistan', label: 'Pakistani Proposals' },
  { href: '/proposals/europe', label: 'European Proposals' },
  { href: '/proposals/gulf', label: 'Gulf Countries Proposals' },
  { href: '/proposals?second=wife', label: 'Second Wife Proposals' },
  { href: '/proposals?second=seeking', label: 'Second Marriage Proposals' },
];

// `phoneOnly` items (the assistant, the language and settings) are in the phone menu only: the wide
// header already has the language switch and the account button, and the assistant has its own button.
function menu(user, accountHref) {
  return [
    { key: 'home', href: '/', label: 'Home', icon: LuHouse },
    // Registration is for visitors: a signed-in member already has an account.
    !user && { key: 'registration', label: 'Registration', icon: LuUserPlus, children: [
      { href: '/register', label: 'Sign Up' },
      { href: '/login', label: 'Login' },
    ] },
    user
      ? { key: 'submit', href: '/submit-profile', label: 'Submit Profile', icon: LuFileUser }
      : { key: 'submit', label: 'Submit Profile', icon: LuFileUser, children: [
        // A new account creates its profile from the dashboard, once the email is confirmed.
        { href: '/register', label: 'With Registration' },
        { href: '/submit-profile', label: 'Without Registration' },
      ] },
    { key: 'fees', href: '/packages', label: 'Fees Structure', icon: LuWallet },
    { key: 'proposals', href: '/proposals', label: 'Proposals', icon: LuHeartHandshake, children: PROPOSAL_LINKS },
    { key: 'fbr', href: '/#registration', label: 'FBR Certificate', icon: LuBadgeCheck },
    { key: 'why', href: '/#why-choose', label: 'Why Al Zaujain', icon: LuAward },
    { key: 'team', href: '/consultants', label: 'Our Team', icon: LuUsers },
    { key: 'contact', href: '/#contact', label: 'Contact Us', icon: LuPhone },
    { key: 'ai', action: 'assistant', label: 'Al Zaujain AI', icon: LuBot, phoneOnly: true },
    { key: 'language', action: 'language', label: 'Urdu', icon: LuLanguages, phoneOnly: true },
    { key: 'settings', href: user ? (user.role === 'user' ? '/dashboard/settings' : accountHref) : '/login?next=/dashboard/settings', label: 'Settings', icon: LuSettings, phoneOnly: true },
  ].filter(Boolean);
}

const navLink = "relative whitespace-nowrap py-2 text-xs font-medium capitalize leading-[18px] no-underline transition-colors duration-200 after:absolute after:inset-x-0 after:bottom-0 after:h-0.5 after:origin-left rtl:after:origin-right after:scale-x-0 after:bg-gold after:transition-transform after:duration-200 after:content-[''] hover:text-[#9b712b] hover:after:scale-x-100 focus-visible:text-[#9b712b] focus-visible:after:scale-x-100";
const YEAR = 60 * 60 * 24 * 365;

export function Header({ phone, phoneIntl, user, unread = 0, announcements = [] }) {
  const t = useT();
  const lang = useLang();
  const router = useRouter();
  const [, startTransition] = useTransition();
  const [open, setOpen] = useState(false);
  // Which group of the phone menu is unfolded: one at a time, as in an accordion.
  const [expanded, setExpanded] = useState(null);
  const pathname = usePathname();
  // The phone menu closes when the page changes or Escape is pressed.
  useEffect(() => { setOpen(false); }, [pathname]);
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (event) => { if (event.key === 'Escape') setOpen(false); };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open]);
  const accountHref = user ? (user.role === 'admin' ? '/admin' : user.role === 'consultant' ? '/consultant' : '/dashboard') : null;
  const items = menu(user, accountHref);
  const accountButton = 'gap-5! px-[17px]! py-[11px]! whitespace-nowrap max-m:gap-1.5! max-m:rounded-full! max-m:px-3.5! max-m:py-2! max-m:text-[11.5px]! max-m:leading-4!';

  const run = (action) => {
    setOpen(false);
    if (action === 'assistant') window.dispatchEvent(new Event(OPEN_ASSISTANT));
    if (action === 'language') {
      document.cookie = `${LANG_COOKIE}=${lang === 'ur' ? 'en' : 'ur'}; path=/; max-age=${YEAR}; samesite=lax`;
      startTransition(() => router.refresh());
    }
  };
  // "Urdu" switches to Urdu; once the site is in Urdu the same item offers English.
  const labelOf = (item) => (item.action === 'language' ? (lang === 'ur' ? 'English' : 'اردو') : t(item.label));

  const row = 'flex min-h-[52px] w-full items-center gap-4 px-2 text-start text-[16px] text-[#1d2733] no-underline transition-colors hover:text-[#90691f]';
  const icon = (Icon) => <Icon aria-hidden="true" className="size-[26px] shrink-0 stroke-[1.5] text-[#1d2733]" />;

  return (
    <>
      <div className="flex items-center justify-between gap-[15px] bg-navy px-[4.5%] py-2.5 text-[10px] leading-[15px] text-white max-m:gap-2.5 max-m:px-[5%] max-m:py-[9px] max-m:text-[8px] max-m:leading-3">
        <AnnouncementBar messages={announcements} />
        <a href={`tel:${phoneIntl}`} className="shrink-0 text-champagne no-underline">{t('Need help?')} <span dir="ltr">{phone}</span></a>
      </div>

      <div className="relative z-20 flex items-center justify-between gap-5 border-b border-[#e9e9e5] bg-white px-[4.5%] py-5 max-m:gap-2 max-m:px-4 max-m:py-3">
        <Brand className="min-w-0" />
        <nav aria-label={t('Main navigation')} className="flex gap-[14px] max-2xl:hidden">
          {items.filter((item) => !item.phoneOnly).map((item) => item.children ? (
            <div key={item.key} className="group relative flex items-center">
              {item.href
                ? <Link href={item.href} className={`${navLink} inline-flex items-center gap-1`}>{t(item.label)} <FaChevronDown aria-hidden="true" className="text-[8px] transition-transform duration-200 group-hover:rotate-180" /></Link>
                : <button type="button" className={`${navLink} inline-flex cursor-pointer items-center gap-1`}>{t(item.label)} <FaChevronDown aria-hidden="true" className="text-[8px] transition-transform duration-200 group-hover:rotate-180" /></button>}
              <div className="invisible absolute start-0 top-full z-30 min-w-60 translate-y-1 rounded-xl border border-line bg-white p-2 opacity-0 shadow-[0_12px_30px_#03223f18] transition duration-200 group-focus-within:visible group-focus-within:translate-y-0 group-focus-within:opacity-100 group-hover:visible group-hover:translate-y-0 group-hover:opacity-100">
                {item.children.map((child) => (
                  <Link key={child.href} href={child.href} className="block whitespace-nowrap rounded-lg px-3 py-2 text-xs font-medium capitalize no-underline hover:bg-cream hover:text-[#90691f]">
                    {t(child.label)}
                  </Link>
                ))}
              </div>
            </div>
          ) : (
            <Link key={item.key} href={item.href} className={navLink}>{t(item.label)}</Link>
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
            <ButtonLink href="/register" size="md" className={accountButton}>
              <span className="max-m:hidden">{t('Register now')}</span><span className="m:hidden">{t('Register')}</span> <span className="max-m:hidden"><Arrow /></span>
            </ButtonLink>
          )}
          <button
            type="button"
            onClick={() => setOpen(!open)}
            aria-expanded={open}
            aria-controls="mobile-navigation"
            aria-label={t(open ? 'Close navigation' : 'Open navigation')}
            className="hidden size-10 cursor-pointer place-items-center rounded-full text-[20px] text-navy transition-colors hover:bg-cream max-2xl:grid"
          >
            {open ? <FaXmark aria-hidden="true" /> : <FaBars aria-hidden="true" />}
          </button>
        </div>
      </div>

      {/* The phone menu: an icon, the name and, for a group, a chevron that unfolds its links. */}
      {open && (
        <nav id="mobile-navigation" aria-label={t('Mobile navigation')} className="relative z-20 border-b border-[#e9e9e5] bg-white px-5 pb-6 pt-5 shadow-[0_14px_30px_#03223f14] 2xl:hidden">
          <p className="mb-2 px-2 text-[15px] font-bold uppercase tracking-[0.06em] text-[#6b7f8f]">{t('Menu')}</p>
          <ul className="grid">
            {items.map((item) => {
              const unfolded = expanded === item.key;
              const label = <span className={`min-w-0 flex-1 capitalize ${item.action === 'language' && lang !== 'ur' ? 'font-[family-name:var(--font-naskh)]' : ''}`}>{labelOf(item)}</span>;
              return (
                <li key={item.key}>
                  {item.children ? (
                    <>
                      <button type="button" onClick={() => setExpanded(unfolded ? null : item.key)} aria-expanded={unfolded} aria-controls={`menu-${item.key}`} className={`${row} cursor-pointer`}>
                        {icon(item.icon)}{label}
                        <LuChevronDown aria-hidden="true" className={`size-6 shrink-0 text-[#1d2733] transition-transform duration-200 ${unfolded ? 'rotate-180' : ''}`} />
                      </button>
                      {unfolded && (
                        <ul id={`menu-${item.key}`} className="mb-1 grid ps-[58px]">
                          {/* A group with its own page (Proposals) lists it first. */}
                          {item.href && (
                            <li><Link href={item.href} onClick={() => setOpen(false)} className="flex min-h-11 items-center text-[15px] text-[#47566a] no-underline hover:text-[#90691f]">{t('All {name}', { name: t(item.label) })}</Link></li>
                          )}
                          {item.children.map((child) => (
                            <li key={child.href}>
                              <Link href={child.href} onClick={() => setOpen(false)} className="flex min-h-11 items-center text-[15px] capitalize text-[#47566a] no-underline hover:text-[#90691f]">{t(child.label)}</Link>
                            </li>
                          ))}
                        </ul>
                      )}
                    </>
                  ) : item.action ? (
                    <button type="button" onClick={() => run(item.action)} className={`${row} cursor-pointer`}>{icon(item.icon)}{label}</button>
                  ) : (
                    <Link href={item.href} onClick={() => setOpen(false)} className={row}>{icon(item.icon)}{label}</Link>
                  )}
                </li>
              );
            })}
          </ul>
        </nav>
      )}
    </>
  );
}
