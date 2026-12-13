'use client';
import { useEffect, useState } from 'react';
import Link from 'next/link';
import { ArrowLeft, ArrowRight, Check, CirclePlay, Megaphone, MousePointerClick, ChartNoAxesColumnIncreasing, Wallet, Users, Eye, ShoppingBag } from 'lucide-react';

const slides = [
  { key: 'taskers', label: 'For Taskers', title: 'Earn Money Online by Completing Digital Tasks.', copy: 'Discover paid opportunities from businesses, creators and advertisers. Test AI tools, watch videos, install apps, visit websites, listen to music and complete other eligible tasks. Build your own store and offer services too.', cta: 'Subscribe to Earn', href: '/signup?role=tasker' },
  { key: 'advertisers', label: 'For Advertisers', title: 'Advertise Smarter. Get Real Results.', copy: 'Promote your music, videos, apps, websites, products and services through clearly defined campaigns completed by eligible Webendy taskers.', cta: 'Start Advertising', href: '/signup?role=advertiser' }
];

export default function HomeSlider() {
  const [active, setActive] = useState(0);
  const slide = slides[active];
  const next = () => setActive(v => (v + 1) % slides.length);
  const prev = () => setActive(v => (v + slides.length - 1) % slides.length);
  useEffect(() => { const timer = window.setInterval(next, 7000); return () => window.clearInterval(timer); }, []);
  return <section className="hero-wrap" aria-label="Webendy introduction">
    <div className="hero-copy">
      <span className="eyebrow"><Megaphone size={15}/> Welcome to Webendy</span>
      <h1>{active === 1 ? <>Advertise Smarter.<br/><span>Get Real Results.</span></> : <>Earn Money Online by<br/><span>Completing Digital Tasks.</span></>}</h1>
      <p>{active === 1 ? 'Reach eligible taskers, promote your brand and track campaign activity.' : 'Discover paid opportunities from businesses, creators and advertisers. Test AI tools, watch videos, install apps, visit websites, listen to music and complete other eligible tasks. Build your own store and offer services too.'}</p>
      <div className="hero-actions"><Link className="btn btn-primary" href={slide.href}>{slide.cta}<ArrowRight size={18}/></Link><Link className="btn btn-outline" href={active === 1 ? '/signup?role=tasker' : '/signup?role=advertiser'}>{active === 1 ? "I'm a Tasker" : "I'm an Advertiser"}<ArrowRight size={17}/></Link></div>
      <div className="social-proof"><div className="avatar-stack"><i>AO</i><i>MK</i><i>SA</i><i>JD</i><b>2K+</b></div><p>Join Webendy to {active === 1 ? 'promote your brand and reach taskers' : 'discover tasks, build a store and grow your digital opportunities'}.</p></div>
    </div>
    <div className={`hero-art ${active === 0 ? 'tasker-art' : 'advertiser-art'}`}>
      <button className="slider-arrow arrow-left" onClick={prev} aria-label="Previous slide"><ArrowLeft/></button>
      <div className="art-content">
        <div className="art-text"><span className="art-kicker">{slide.label}</span><p>{active === 1 ? 'Post tasks, promote your music, videos, apps, websites, products and services, and track campaign activity.' : 'Test AI tools, watch sponsored videos, install apps, visit websites, listen to music and earn from approved tasks.'}</p><Link href={slide.href} className="art-link">Learn More <ArrowRight size={16}/></Link></div>
        {active === 1 ? <div className="network-visual"><div className="network-orbit orbit-one"/><div className="network-orbit orbit-two"/><span className="person p-one">AM</span><span className="person p-two">KO</span><span className="person p-three">TA</span><span className="float-icon fi-one"><Megaphone/></span><span className="float-icon fi-two"><MousePointerClick/></span><span className="float-icon fi-three"><ChartNoAxesColumnIncreasing/></span><div className="campaign-mini"><b>Promote My Brand</b><small>Budget</small><strong>₦50,000</strong><small>Reach</small><strong className="blue">12,450 Taskers</strong><span>Post Task <ArrowRight size={13}/></span></div></div> : <div className="tasker-visual"><div className="person-illustration"><div className="person-head"/><div className="person-body"/><div className="laptop">W</div></div><div className="earning-card"><small>Task opportunities</small><b>Rewards vary by campaign</b><div><Check/> Sponsored video tasks <strong>View reward</strong></div><div><Check/> Website and app testing <strong>View reward</strong></div><div><Check/> AI and content reviews <strong>View reward</strong></div></div></div>}
      </div>
      <button className="slider-arrow arrow-right" onClick={next} aria-label="Next slide"><ArrowRight/></button>
      <div className="slider-dots">{slides.map((s,i)=><button key={s.key} className={active===i?'active':''} onClick={()=>setActive(i)} aria-label={`Show ${s.label} slide`}/>)}</div>
    </div>
    <div className="audience-switch"><button className={active===0?'selected':''} onClick={()=>setActive(0)}><Users size={18}/> For Taskers</button><button className={active===1?'selected':''} onClick={()=>setActive(1)}><Megaphone size={18}/> For Advertisers</button></div>
  </section>;
}
