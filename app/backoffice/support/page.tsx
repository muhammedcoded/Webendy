'use client';
import {useCallback,useEffect,useState,type FormEvent} from 'react';
import {MessageCircle,RefreshCw,Search,Send,CheckCircle2,Clock3,AlertCircle} from 'lucide-react';
import {createClient} from '@/lib/supabase/client';
type Ticket={id:string,ticket_number:string,user_id:string,subject:string,category:string|null,priority:string,status:string,created_at:string,user_name:string};
type TicketRow={id:string,ticket_number:string,user_id:string,subject:string,category:string|null,priority:string,status:string,created_at:string};
type ProfileRow={id:string,full_name:string|null,username?:string|null,primary_role?:string|null};
type MessageRow={id:string,sender_id:string,body:string,created_at:string};
type SupportMessageView = MessageRow & { sender: string };
export default function SupportPage(){const[tickets,setTickets]=useState<Ticket[]>([]);const[selected,setSelected]=useState<Ticket|null>(null);const[messages,setMessages]=useState<SupportMessageView[]>([]);const[reply,setReply]=useState('');const[filter,setFilter]=useState('All');const[query,setQuery]=useState('');const[busy,setBusy]=useState(false);const[loading,setLoading]=useState(true);const[notice,setNotice]=useState('');
 const load=useCallback(async()=>{setLoading(true);try{const s=createClient();const{data,error}=await s.from('support_tickets').select('id,ticket_number,user_id,subject,category,priority,status,created_at').order('created_at',{ascending:false}).limit(500);if(error)throw error;const ids=[...new Set((data||[]).map((x:TicketRow)=>x.user_id))];let profiles: ProfileRow[] = [];
 if (ids.length) {
   const profileResult = await s.from('profiles').select('id,full_name,username').in('id',ids);
   if (profileResult.error) throw profileResult.error;
   profiles = (profileResult.data ?? []) as ProfileRow[];
 }
 const profileMap = new Map<string, ProfileRow>();
 for (const profile of profiles) profileMap.set(profile.id, profile);
 setTickets((data || []).map((row: TicketRow) => ({
   ...row,
   user_name: profileMap.get(row.user_id)?.full_name || profileMap.get(row.user_id)?.username || 'User'
 })));}catch(e){setNotice(e instanceof Error?e.message:'Unable to load support tickets.')}finally{setLoading(false)}},[]);
 useEffect(()=>{load()},[load]);
 async function openTicket(ticket:Ticket){setSelected(ticket);const s=createClient();const{data,error}=await s.from('support_messages').select('id,sender_id,body,created_at').eq('ticket_id',ticket.id).order('created_at');if(error){setNotice(error.message);return;}const messageRows=(data ?? []) as MessageRow[];const ids=[...new Set(messageRows.map((row:MessageRow)=>row.sender_id))];let profiles: ProfileRow[] = [];
 if (ids.length) {
   const profileResult = await s.from('profiles').select('id,full_name,primary_role').in('id',ids);
   if (profileResult.error) throw profileResult.error;
   profiles = (profileResult.data ?? []) as ProfileRow[];
 }
 const profileMap = new Map<string, ProfileRow>();
 for (const profile of profiles) profileMap.set(profile.id, profile);
 setMessages(messageRows.map((row: MessageRow) => ({
   ...row,
   sender: profileMap.get(row.sender_id)?.full_name || profileMap.get(row.sender_id)?.primary_role || 'User'
 })));}
 async function sendReply(e:FormEvent){e.preventDefault();if(!selected||!reply.trim())return;setBusy(true);try{const s=createClient();const{data:{user}}=await s.auth.getUser();const{error}=await s.from('support_messages').insert({ticket_id:selected.id,sender_id:user!.id,body:reply.trim()});if(error)throw error;setReply('');await openTicket(selected);setNotice('Reply saved.');}catch(e){setNotice(e instanceof Error?e.message:'Unable to send reply.')}finally{setBusy(false)}}
 async function updateStatus(status:string){if(!selected)return;setBusy(true);try{const s=createClient();const{error}=await s.from('support_tickets').update({status}).eq('id',selected.id);if(error)throw error;await load();setSelected({...selected,status});setNotice('Ticket status updated.');}catch(e){setNotice(e instanceof Error?e.message:'Unable to update ticket.')}finally{setBusy(false)}}
 const filtered=tickets.filter(t=>(filter==='All'||t.status===filter.toLowerCase().replaceAll(' ','_'))&&`${t.ticket_number} ${t.subject} ${t.user_name}`.toLowerCase().includes(query.toLowerCase()));
 return <><div className="admin-page-heading"><div><h1>Support Center</h1><p>Manage real customer support tickets and conversations.</p></div><button className="outline-action" onClick={load}><RefreshCw size={15}/> Refresh</button></div><div className="support-tabs">{['All','Open','In Progress','Waiting User','Resolved','Closed'].map(t=><button key={t} className={filter===t?'selected':''} onClick={()=>setFilter(t)}>{t}</button>)}</div><div className="support-grid"><section className="report-panel recent-tickets"><div className="panel-heading"><h3>Support Tickets</h3><span>{filtered.length} records</span></div><label className="table-search"><Search size={14}/><input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Search tickets..."/></label>{loading?<p>Loading tickets…</p>:filtered.map(t=><button className={`ticket-row ${selected?.id===t.id?'selected':''}`} key={t.id} onClick={()=>openTicket(t)}><span className="ticket-icon"><MessageCircle size={15}/></span><span><b>{t.subject}</b><small>{t.ticket_number} · {t.user_name}</small></span><em className={`ticket-status ${t.status}`}>{t.status.replaceAll('_',' ')}</em><small>{new Date(t.created_at).toLocaleDateString('en-NG')}</small></button>)}{!loading&&!filtered.length&&<div className="management-empty"><MessageCircle/><b>No tickets found</b><span>New customer support tickets will appear here.</span></div>}</section><section className="report-panel ai-support"><div className="panel-heading"><div><h3>{selected?selected.ticket_number:'Ticket conversation'}</h3><p>{selected?selected.subject:'Select a ticket to view its messages.'}</p></div>{selected&&<select value={selected.status} onChange={e=>updateStatus(e.target.value)} disabled={busy}><option value="open">Open</option><option value="in_progress">In Progress</option><option value="waiting_user">Waiting User</option><option value="resolved">Resolved</option><option value="closed">Closed</option></select>}</div>{selected?<><div className="chat-area">{messages.map(m=><div className={m.sender_id===selected.user_id?'chat-user':'chat-answer'} key={m.id}><b>{m.sender}</b><p>{m.body}</p><small>{new Date(m.created_at).toLocaleString('en-NG')}</small></div>)}{!messages.length&&<p>No messages in this ticket yet.</p>}</div><form className="chat-input" onSubmit={sendReply}><input value={reply} onChange={e=>setReply(e.target.value)} placeholder="Write a reply to the customer…" required/><button disabled={busy}><Send size={16}/></button></form></>:<div className="management-empty"><AlertCircle/><b>No ticket selected</b><span>Choose a ticket from the list to view the conversation.</span></div>}</section></div>{notice&&<button className="admin-toast" onClick={()=>setNotice('')}><CheckCircle2 size={15}/>{notice}</button>}</>;
}
