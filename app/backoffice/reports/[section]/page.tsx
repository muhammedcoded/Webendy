import {redirect} from 'next/navigation';
export default async function ReportSection({params}:{params:Promise<{section:string}>}){
 const{section}=await params;
 const destinations:Record<string,string>={
  earnings:'/backoffice/finance/task-earnings',payouts:'/backoffice/finance/payouts',transactions:'/backoffice/finance/transactions',subscriptions:'/backoffice/finance/subscriptions',revenue:'/backoffice/finance/revenue',referrals:'/backoffice/referrals',tasks:'/backoffice/tasks',users:'/backoffice/users',
 };
 redirect(destinations[section]||'/backoffice');
}
