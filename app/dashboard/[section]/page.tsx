import DashboardPage from "@/components/customer/DashboardPage";
export default async function Page({params}:{params:Promise<{section:string}>}){const {section}=await params;return <DashboardPage section={section}/>}
