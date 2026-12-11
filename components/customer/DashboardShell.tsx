"use client";
import Link from "next/link";
import {usePathname,useRouter} from "next/navigation";
import {useEffect,useState,type ReactNode} from "react";
import {Activity, Bell, Bookmark, BriefcaseBusiness, Building2, CheckSquare, ChevronDown, CircleDollarSign, ClipboardList, CreditCard, Gift, Home, LogOut, Menu, MessageSquare, Landmark, Newspaper, Package, Search, Settings, ShieldCheck, Store, Wallet, X, Megaphone, UserRound, LayoutDashboard, Smartphone} from "lucide-react";
import Logo from "@/components/Logo";
import {createClient} from "@/lib/supabase/client";
const items=[
 ["Home","/dashboard",Home],["Wallet","/dashboard/wallet",Wallet],["Bank Accounts","/dashboard/bank-accounts",Landmark],["Earn","/dashboard/earn",CircleDollarSign],["Tasks","/dashboard/tasks",ClipboardList],["Referrals","/dashboard/referrals",Gift],["Manage My Shop","/dashboard/business",Store],["Products","/dashboard/products",Package],["Market","/dashboard/market",Store],["Services","/dashboard/services",BriefcaseBusiness],["Cheap Airtime & Data","/dashboard/airtime-data",Smartphone],["News & Feeds","/dashboard/news",Newspaper],["Messages","/dashboard/messages",MessageSquare],["Saved","/dashboard/saved",Bookmark],["Subscription","/dashboard/subscription",CreditCard],["Settings","/dashboard/settings",Settings]
] as const;
export default function DashboardShell({children}:{children:ReactNode}){
 const path=usePathname(),router=useRouter();const [mobile,setMobile]=useState(false);const [profile,setProfile]=useState({name:"",email:"",username:""});const [wallet,setWallet]=useState("₦0.00");const [plan,setPlan]=useState("No active plan");const [expiry,setExpiry]=useState("");
 useEffect(()=>{let alive=true;(async()=>{try{const supabase=createClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return;const[{data:p},{data:w},{data:s}] = await Promise.all([supabase.from("profiles").select("full_name,email,username").eq("id",user.id).maybeSingle(),supabase.from("wallets").select("balance_kobo").eq("user_id",user.id).eq("wallet_type","task").maybeSingle(),supabase.from("user_subscriptions").select("status,ends_at,subscription_plans(name)").eq("user_id",user.id).eq("status","active").order("ends_at",{ascending:false}).limit(1).maybeSingle()]);if(!alive)return;if(p)setProfile({name:p.full_name||"",email:p.email||user.email||"",username:p.username||""});if(w)setWallet("₦"+(Number(w.balance_kobo)/100).toLocaleString("en-NG",{minimumFractionDigits:2}));if(s){const pl=Array.isArray(s.subscription_plans)?s.subscription_plans[0]:s.subscription_plans;setPlan(pl?.name||"Active plan");setExpiry(s.ends_at?new Date(s.ends_at).toLocaleDateString("en-NG"):"");}}catch(e){console.error("Dashboard shell load failed",e)}})();return()=>{alive=false}},[]);
 async function logout(){const supabase=createClient();await supabase.auth.signOut();router.replace("/login");router.refresh();}
 const active=(href:string)=>href==="/dashboard"?path==="/dashboard":path===href||path.startsWith(href+"/");
 return <div className="customer-app">
  <aside className={`customer-sidebar ${mobile?"customer-sidebar-open":""}`}>
   <div className="customer-brand"><Link href="/dashboard"><Logo/></Link><button className="customer-close" onClick={()=>setMobile(false)}><X/></button></div>
   <nav>{items.map(([label,href,Icon])=><Link key={href} href={href} onClick={()=>setMobile(false)} className={active(href)?"active":""}><Icon size={18}/><span>{label}</span>{label==="Earn"&&<small className="new-pill">New</small>}</Link>)}</nav>
   <div className="customer-sub-card"><div><b>Subscription</b><span>{plan==="No active plan"?"Inactive":"Active"}</span></div><small>{expiry?"Expires on":"Current plan"}</small><strong>{expiry||"Choose a plan"}</strong><p>{plan}</p><Link href="/dashboard/subscription">Manage Subscription</Link></div>
   <div className="customer-sidebar-promo"><b>Discover the Market</b><p>Explore products and businesses published on Webendy.</p><span>↗</span><Link href="/dashboard/market">Explore Market</Link></div>
  </aside>
  <div className="customer-main">
   <header className="customer-topbar"><button className="customer-menu" onClick={()=>setMobile(!mobile)}><Menu/></button><div className="customer-search"><Search size={17}/><input placeholder="Search Webendy news and articles..." onKeyDown={e=>{if(e.key==="Enter")router.push("/dashboard/news");}}/><kbd>Enter</kbd></div><div className="customer-top-actions"><Link href="/dashboard/wallet" className="wallet-chip"><Wallet size={17}/><span>Wallet<strong>{wallet}</strong></span></Link><Link href="/dashboard/notifications" className="customer-icon-btn" aria-label="Notifications"><Bell/></Link><Link href="/dashboard/messages" className="customer-icon-btn"><MessageSquare/></Link><Link href="/dashboard/settings" className="customer-user"><span className="customer-avatar">{profile.name.split(" ").map(v=>v[0]).join("").slice(0,2).toUpperCase()||"U"}</span><span><b>{profile.name}</b><small>Tasker</small></span><ChevronDown size={14}/></Link><button className="customer-logout" title="Log out" onClick={logout}><LogOut size={17}/></button></div></header>
   <main className="customer-content">{children}</main>
   <nav className="customer-bottom-nav">{[["Home","/dashboard",Home],["Earn","/dashboard/earn",CircleDollarSign],["Tasks","/dashboard/tasks",CheckSquare],["News","/dashboard/news",Newspaper],["Profile","/dashboard/settings",UserRound]].map(([n,h,I]:any)=><Link key={h} href={h} className={active(h)?"active":""}><I size={21}/><span>{n}</span></Link>)}</nav>
  </div>
  {mobile&&<button className="customer-backdrop" onClick={()=>setMobile(false)} aria-label="Close menu"/>}
 </div>
}
