import ManagementPage from '@/components/backoffice/ManagementPage';
import TaskReviewPage from '@/components/backoffice/TaskReviewPage';
import CampaignReviewPage from '@/components/backoffice/CampaignReviewPage';
import StaffManagementPage from '@/components/backoffice/StaffManagementPage';
import NewsManagementPage from '@/components/backoffice/NewsManagementPage';
export default async function AdminSection({params}:{params:Promise<{slug:string[]}>}){
 const {slug}=await params;const key=slug[0]||'users';
 if(key==='tasks')return <TaskReviewPage/>;
 if(key==='promotions')return <CampaignReviewPage/>;
 if(key==='admins')return <StaffManagementPage/>;
 if(key==='news')return <NewsManagementPage/>;
 return <ManagementPage section={key}/>;
}
