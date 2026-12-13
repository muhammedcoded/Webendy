'use client';
import { useState } from 'react';
import Link from 'next/link';
import Logo from './Logo';
import { Menu, X } from 'lucide-react';
const items=[['Home','/'],['How It Works','/how-it-works'],['For Taskers','/for-taskers'],['For Advertisers','/for-advertisers'],['Marketplace','/marketplace'],['Services','/services'],['Pricing','/pricing'],['About Us','/about']];
export default function SiteHeader(){const [open,setOpen]=useState(false);return <header className="site-header"><div className="header-inner"><Logo/><nav className="desktop-nav">{items.map(([label,href],i)=><Link key={label} className={i===0?'nav-active':''} href={href}>{label}</Link>)}</nav><div className="header-actions"><Link href="/login" className="login-link">Login</Link><Link href="/signup" className="btn btn-primary header-cta">Get Started</Link></div><button className="mobile-menu" onClick={()=>setOpen(v=>!v)} aria-label={open?'Close navigation':'Open navigation'}>{open?<X/>:<Menu/>}</button></div>{open&&<nav className="mobile-nav">{items.map(([label,href])=><Link key={label} href={href} onClick={()=>setOpen(false)}>{label}</Link>)}<Link href="/login" onClick={()=>setOpen(false)}>Login</Link><Link href="/signup" onClick={()=>setOpen(false)}>Get Started</Link></nav>}</header>}
