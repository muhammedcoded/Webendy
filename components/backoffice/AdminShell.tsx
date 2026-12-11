'use client';
import Link from 'next/link';
import {usePathname} from 'next/navigation';
import {useState,useEffect,type ReactNode} from 'react';
import {useRouter} from 'next/navigation';
import {Activity, Bell, BriefcaseBusiness, Building2, ChevronDown, CircleHelp, CreditCard, FileBarChart, Gift, LayoutDashboard, Menu, MessageSquare, Moon, Newspaper, Package, Settings, ShieldCheck, SlidersHorizontal, Wallet, Users, X, Megaphone, ClipboardList, HandCoins, LogOut, TrendingUp, ReceiptText, Landmark, Download, Smartphone} from 'lucide-react';
import Logo from '@/components/Logo';
import {createClient} from '@/lib/supabase/client';
const nav=[
 {label:'Overview',href:'/backoffice',icon:LayoutDashboard},
 {label:'Users',href:'/backoffice/users',icon:Users},
 {label:'Businesses',href:'/backoffice/businesses',icon:Building2},
 {label:'Products',href:'/backoffice/products',icon:Package},
 {label:'Services Marketplace',href:'/backoffice/services',icon:BriefcaseBusiness},
  {label:'Tasks & Earnings',href:'/backoffice/tasks',icon:ClipboardList},
 {label:'News & Feeds',href:'/backoffice/news',icon:Newspaper},
 {label:'Referrals',href:'/backoffice/reports/referrals',icon:Gift},
 {label:'Promotion / Ads',href:'/backoffice/promotions',icon:Megaphone},
 {label:'Wallets & Transactions',href:'/backoffice/reports/transactions',icon:Wallet},
 {label:'Payouts',href:'/backoffice/reports/payouts',icon:HandCoins},
 {label:'Finance Dashboard',href:'/backoffice/finance',icon:Activity},
 {label:'Payout Requests',href:'/backoffice/finance/payouts',icon:HandCoins},
 {label:'Affiliate Earnings',href:'/backoffice/finance/affiliate-earnings',icon:Gift},
 {label:'Task Earnings',href:'/backoffice/finance/task-earnings',icon:ClipboardList},
 {label:'Revenue',href:'/backoffice/finance/revenue',icon:TrendingUp},
 {label:'Finance Subscriptions',href:'/backoffice/finance/subscriptions',icon:CreditCard},
 {label:'Finance Transactions',href:'/backoffice/finance/transactions',icon:Wallet},
 {label:'Refunds',href:'/backoffice/finance/refunds',icon:ReceiptText},
 {label:'Bank Accounts',href:'/backoffice/finance/bank-accounts',icon:Landmark},
 {label:'Finance Reports',href:'/backoffice/finance/reports',icon:FileBarChart},
 {label:'User Payout History',href:'/backoffice/finance/user-history',icon:Users},
 {label:'Finance Exports',href:'/backoffice/finance/exports',icon:Download},
 {label:'Reports & Analytics',href:'/backoffice/reports/earnings',icon:FileBarChart},
 {label:'Messages',href:'/backoffice/messages',icon:MessageSquare},
 {label:'Support',href:'/backoffice/support',icon:CircleHelp},
 {label:'Admin Users & Roles',href:'/backoffice/admins',icon:ShieldCheck},
 {label:'Airtime & Data Settings',href:'/backoffice/vtu',icon:Smartphone},
 {label:'Platform Settings',href:'/backoffice/settings',icon:Settings},
 {label:'Notifications',href:'/backoffice/notifications',icon:Bell},
 {label:'Audit Logs',href:'/backoffice/audit-logs',icon:SlidersHorizontal},
];
export default function AdminShell({children}:{children:ReactNode}){
 const pathname=usePathname(); const router=useRouter(); const [mobile,setMobile]=useState(false); const [dark,setDark]=useState(false); const [globalSearch,setGlobalSearch]=useState(''); const [adminRole,setAdminRole]=useState(''); const [adminEmail,setAdminEmail]=useState('');
 useEffect(()=>{let alive=true; (async()=>{try{const supabase=createClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return;const{data:profile}=await supabase.from('profiles').select('primary_role,email').eq('id',user.id).maybeSingle();if(alive&&profile){setAdminRole(String(profile.primary_role).replaceAll('_',' ').replace(/\b\w/g,c=>c.toUpperCase()));setAdminEmail(profile.email||user.email||'');}}catch{}})();return()=>{alive=false}},[]);
 const financeOnly=adminRole.toLowerCase()==='finance admin';
 const financeLabels=['Finance Dashboard','Payout Requests','Affiliate Earnings','Task Earnings','Revenue','Finance Subscriptions','Finance Transactions','Refunds','Bank Accounts','Finance Reports','User Payout History','Finance Exports'];
 const roleKey=adminRole.toLowerCase();const visibleNav=!adminRole?[]:financeOnly?nav.filter(item=>financeLabels.includes(item.label)):roleKey==='task uploader'?nav.filter(item=>['Overview','Tasks & Earnings','News & Feeds','Support'].includes(item.label)):roleKey==='support admin'?nav.filter(item=>['Users','Messages','Support','Notifications'].includes(item.label)):roleKey==='manager'?nav.filter(item=>!['Admin Users & Roles','Platform Settings','Airtime & Data Settings',...financeLabels].includes(item.label)):nav;
 async function logout(){const supabase=createClient();await supabase.auth.signOut();router.replace('/backoffice/login');router.refresh();}
 const active=(href:string)=>href==='/backoffice'?pathname==='/backoffice':href==='/backoffice/finance'?pathname===href:pathname===href||pathname.startsWith(href+'/')||(href==='/backoffice/reports/earnings'&&pathname.startsWith('/backoffice/reports'));
 return <div className={`admin-app ${dark?'admin-dark':''}`}>
  <aside className={`admin-sidebar ${mobile?'sidebar-open':''}`}>
   <div className="admin-brand"><Link href="/backoffice"><Logo/><span className="admin-brand-role">{adminRole}</span></Link><button className="sidebar-close" onClick={()=>setMobile(false)} aria-label="Close menu"><X size={18}/></button></div>
   <nav className="admin-nav">{visibleNav.map(({label,href,icon:Icon})=><Link key={label} href={href} onClick={()=>setMobile(false)} className={active(href)?'active':''}><Icon size={16}/><span>{label}</span></Link>)}</nav>
   <div className="platform-balance"><small>Financial operations</small><p>Live balances and settlement records are available in the Finance Department.</p><Link href="/backoffice/finance">Open Finance Overview <span>→</span></Link></div>
  </aside>
  <div className="admin-main"><header className="admin-topbar"><button className="admin-menu" onClick={()=>setMobile(!mobile)} aria-label="Toggle menu"><Menu/></button><div className="admin-search"><span>⌕</span><input placeholder="Search users, businesses, tasks..." value={globalSearch} onChange={e=>setGlobalSearch(e.target.value)} onKeyDown={e=>{if(e.key==='Enter'&&globalSearch.trim())router.push(`/backoffice/users?q=${encodeURIComponent(globalSearch.trim())}`)}}/><kbd>Enter</kbd></div><div className="admin-top-actions"><button onClick={()=>setDark(!dark)} aria-label="Toggle theme"><Moon size={20}/></button><Link className="top-notify" aria-label="Notifications" href='/backoffice/notifications'><Bell size={20}/></Link><Link className="top-notify" aria-label="Messages" href={roleKey==='finance admin'?'/backoffice/finance':'/backoffice/messages'}><MessageSquare size={20}/></Link><Link className="admin-profile" href={roleKey==='finance admin'?'/backoffice/finance':'/backoffice/settings'}><span className="profile-avatar">{adminRole.split(' ').map(part=>part[0]).join('').slice(0,2).toUpperCase()}</span><span><b>{adminRole}</b><small>{adminEmail}</small></span><ChevronDown size={14}/></Link><button className="admin-logout" onClick={logout} title="Sign out"><LogOut size={17}/></button></div></header><main className="admin-content">{children}</main></div>
  {mobile&&<button className="mobile-backdrop" onClick={()=>setMobile(false)} aria-label="Close navigation"/>}
 </div>
}
