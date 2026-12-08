'use client';
import {usePathname} from 'next/navigation';
import AdminShell from '@/components/backoffice/AdminShell';
import type { ReactNode } from 'react';
export default function BackofficeLayout({children}:{children:ReactNode}){
 const pathname=usePathname();
 if(pathname==='/backoffice/login') return <>{children}</>;
 return <AdminShell>{children}</AdminShell>;
}
