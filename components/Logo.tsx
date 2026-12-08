import Link from 'next/link';
export default function Logo({ light = false }: { light?: boolean }) {
  return <Link href="/" className={`brand ${light ? 'brand-light' : ''}`} aria-label="Webendy home"><span className="brand-mark">W</span><span>Webendy</span></Link>;
}
