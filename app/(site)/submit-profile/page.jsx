import Link from 'next/link';
import { ProfileCreator } from '@/components/admin/ProfileCreator';
import { Urdu } from '@/components/ui/Text';
import { currentUser } from '@/lib/auth.js';
import { activeCountries, casteOptions } from '@/lib/places.js';
import { getT } from '@/lib/i18n/server.js';

export const dynamic = 'force-dynamic';
export const metadata = { title: 'Submit a matrimonial profile', description: 'Submit a matrimonial profile to Al Zaujain. No account is needed.' };

// Laid out as the app's form screen: a plain title, one narrow column, and no footer below the form
// (see components/layout/FooterGate.jsx).
export default async function SubmitProfilePage() {
  const t = await getT();
  const user = await currentUser();
  return (
    <main className="min-h-[70vh] bg-cream">
      <div className="mx-auto max-w-[620px] px-4 pb-16 pt-6">
        <div className="mb-3 flex flex-wrap items-baseline justify-between gap-x-3">
          <h1 className="font-quicksand text-[22px] font-bold text-navy">{t('Submit a profile')}</h1>
          <Urdu heading className="text-base leading-9 text-[#9b712b]">اپنا رشتہ جمع کرائیں</Urdu>
        </div>
        <p className="mb-4 text-[13px] leading-5 text-muted">
          {t(user ? 'Fields marked with a lock are never shown publicly.' : 'No account needed. Fields marked with a lock are never shown publicly.')}
          {!user && <> {t('Already registered?')} <Link href="/login?next=/submit-profile" className="font-semibold text-navy underline">{t('Sign in')}</Link> {t('so this profile is added to your account.')}</>}
        </p>
        <ProfileCreator member countries={await activeCountries()} castes={await casteOptions()} initial={user ? { contact_email: user.email, contact_phone: user.phone ?? '' } : {}} />
      </div>
    </main>
  );
}
