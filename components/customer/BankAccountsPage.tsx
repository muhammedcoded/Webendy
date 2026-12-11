"use client";
import {useEffect,useState,type FormEvent} from "react";
import {Landmark,Plus,ShieldCheck,RefreshCw,KeyRound,LockKeyhole, Pencil, X} from "lucide-react";
import {createClient} from "@/lib/supabase/client";
type BankAccount={id:string,bank_name:string,account_number_last4:string,account_name:string,verification_status:string,is_default:boolean};
type Bank={name:string,code:string};
export default function BankAccountsPage(){
 const[accounts,setAccounts]=useState<BankAccount[]>([]);const[banks,setBanks]=useState<Bank[]>([]);
 const[bankName,setBankName]=useState("");const[bankCode,setBankCode]=useState("");const[accountNumber,setAccountNumber]=useState("");
 const[loading,setLoading]=useState(false);const[busy,setBusy]=useState(false);const[error,setError]=useState("");const[notice,setNotice]=useState("");
 const[transactionPin,setTransactionPin]=useState("");const[password,setPassword]=useState("");const[editTarget,setEditTarget]=useState<BankAccount|null>(null);
 async function load(){setLoading(true);try{const r=await fetch("/api/bank-accounts");const d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to load bank accounts");setAccounts(d.accounts||[]);}catch(e){setError(e instanceof Error?e.message:"Unable to load bank accounts.");}finally{setLoading(false);}}
 async function loadBanks(){try{const r=await fetch("/api/bank-accounts/banks");const d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to load bank directory");setBanks(d.banks||[]);}catch(e){setError(e instanceof Error?e.message:"Unable to load bank directory.");}}
 useEffect(()=>{load();loadBanks();},[]);
 function startEdit(a:BankAccount){setEditTarget(a);setBankCode("");setBankName("");setAccountNumber("");setPassword("");setTransactionPin("");setError("");setNotice("");}
 function cancelEdit(){setEditTarget(null);setBankCode("");setBankName("");setAccountNumber("");setPassword("");setTransactionPin("");}
 async function save(e:FormEvent){e.preventDefault();setBusy(true);setError("");setNotice("");try{
   const supabase=createClient();const{data:{user}}=await supabase.auth.getUser();if(!user?.email)throw new Error("Sign in again before changing your payout account.");
   if(editTarget){const{error:authError}=await supabase.auth.signInWithPassword({email:user.email,password});if(authError)throw new Error("Your account password is incorrect. Please try again.");}
   const r=await fetch("/api/bank-accounts",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({bankName,bankCode,accountNumber,transactionPin,password:editTarget?password:undefined,isDefault:accounts.length===0||Boolean(editTarget?.is_default),replacesAccountId:editTarget?.id||null})});
   const d=await r.json();if(!r.ok)throw new Error(d.error||"Unable to verify bank account.");
   setNotice(editTarget?"Payout bank account updated successfully.":"Bank account verified and saved successfully.");
   setBankName("");setBankCode("");setAccountNumber("");setTransactionPin("");setPassword("");setEditTarget(null);await load();
  }catch(e){setError(e instanceof Error?e.message:"Unable to save bank account.");}finally{setBusy(false);}}
 return <div className="customer-page"><div className="customer-page-heading"><div><h1>Bank Accounts</h1><p>Add, verify or replace the bank account where your Webendy withdrawals should be paid.</p></div><button className="customer-btn outline" onClick={load}><RefreshCw size={15}/> Refresh</button></div>
  <div className="customer-two-col"><section className="customer-panel"><div className="customer-panel-head"><h3><Landmark size={18}/>{editTarget?"Replace payout bank account":"Add a bank account"}</h3>{editTarget&&<button className="customer-btn outline" type="button" onClick={cancelEdit}><X size={14}/> Cancel</button>}</div>
   <form className="settings-form" onSubmit={save}>
    <label>Bank<select value={bankCode} onChange={e=>{const selected=banks.find(b=>b.code===e.target.value);setBankCode(e.target.value);setBankName(selected?.name||"");}} required><option value="">Select your bank</option>{banks.map(b=><option key={b.code} value={b.code}>{b.name}</option>)}</select></label>
    <label>New Account Number<input value={accountNumber} onChange={e=>setAccountNumber(e.target.value.replace(/\D/g,""))} inputMode="numeric" maxLength={10} minLength={10} required placeholder="10-digit account number"/></label>
    {editTarget&&<label>Confirm your Webendy password<input type="password" value={password} onChange={e=>setPassword(e.target.value)} required autoComplete="current-password" placeholder="Enter your account password"/></label>}
    <label><span className="security-field-label"><KeyRound size={14}/> Transaction PIN</span><input type="password" value={transactionPin} onChange={e=>setTransactionPin(e.target.value.replace(/\D/g,"").slice(0,6))} inputMode="numeric" maxLength={6} required placeholder="Enter your 6-digit transaction PIN"/></label>
    <p>Paystack will verify the new account name and register a transfer recipient. Your full account number is encrypted before it is stored. {editTarget?"Your previous payout destination is removed only after the new account is verified.":""}</p>
    <button className="customer-btn" disabled={busy||transactionPin.length!==6}><Plus size={16}/>{busy?"Verifying…":editTarget?"Verify & Replace Bank Account":"Verify & Save Bank Account"}</button>
    {error&&<p role="alert" className="form-error">{error}</p>}{notice&&<p role="status" className="form-success">{notice}</p>}
   </form>
  </section>
  <section className="customer-panel"><div className="customer-panel-head"><h3>Saved payout destinations</h3><span>{accounts.length} account(s)</span></div>
   {loading?<p>Loading bank accounts…</p>:accounts.length?accounts.map(a=><div key={a.id} className="bank-account-row"><div className="bank-account-icon"><Landmark size={18}/></div><div className="bank-account-details"><b>{a.bank_name}</b><small>{a.account_name} · •••• {a.account_number_last4}</small></div><strong>{a.verification_status==="verified"?<><ShieldCheck size={15}/> Verified</>:"Pending"}</strong><button type="button" className="bank-account-edit" onClick={()=>startEdit(a)}><Pencil size={13}/> Edit</button></div>):<div className="empty-state">No verified bank accounts yet. Add one to request withdrawals.</div>}
  </section></div>
 </div>;
}
