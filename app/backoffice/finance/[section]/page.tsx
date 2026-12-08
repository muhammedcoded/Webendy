import FinanceDepartment from '@/components/backoffice/FinanceDepartment';
export default async function FinanceSection({params}:{params:Promise<{section:string}>}){const {section}=await params;return <FinanceDepartment section={section}/>}
