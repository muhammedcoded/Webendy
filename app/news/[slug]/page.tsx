import Link from 'next/link';
import {notFound} from 'next/navigation';
import {createClient} from '@/lib/supabase/server';
export default async function NewsArticlePage({params}:{params:Promise<{slug:string}>}){
 const {slug}=await params;const supabase=await createClient();
 const {data:article,error}=await supabase.from('news_posts').select('title,slug,excerpt,body,category,cover_image_url,published_at').eq('slug',slug).eq('status','published').maybeSingle();
 if(error||!article)notFound();
 const paragraphs=String(article.body||'').split(/\n\s*\n/).filter(Boolean);
 return <main style={{maxWidth:900,margin:'0 auto',padding:'48px 22px 80px'}}><Link href="/dashboard/news" style={{color:'#16834b',fontWeight:700}}>← Back to News & Feeds</Link><article style={{marginTop:28}}><span style={{color:'#16834b',fontWeight:700,fontSize:13}}>{article.category||'Webendy News'}</span><h1 style={{fontSize:'clamp(32px,5vw,52px)',lineHeight:1.12,margin:'14px 0'}}>{article.title}</h1><p style={{color:'#667085',fontSize:14}}>{article.published_at?new Date(article.published_at).toLocaleDateString('en-NG',{dateStyle:'long'}):''}</p>{article.cover_image_url&&<img src={article.cover_image_url} alt="" style={{width:'100%',maxHeight:460,objectFit:'cover',borderRadius:18,margin:'24px 0'}}/>}<p style={{fontSize:19,lineHeight:1.7,fontWeight:600,color:'#344054'}}>{article.excerpt}</p><div style={{fontSize:17,lineHeight:1.9,color:'#344054',marginTop:28}}>{paragraphs.map((p:string,i:number)=><p key={i} style={{margin:'0 0 20px',whiteSpace:'pre-wrap'}}>{p}</p>)}</div></article></main>
}
