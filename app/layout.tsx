import type { Metadata } from 'next';
import './globals.css';
import type { ReactNode } from 'react';

export const metadata: Metadata = {
  title: 'Webendy | Do Tasks. Earn Money. Grow Your Online Business.',
  description: 'Webendy connects advertisers with taskers, helping businesses reach real people while people earn by completing tasks and growing their online shops.'
};

export default function RootLayout({ children }: Readonly<{ children: ReactNode }>) {
  return <html lang="en"><body>{children}</body></html>;
}
