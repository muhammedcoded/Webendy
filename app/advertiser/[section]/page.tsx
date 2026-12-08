import AdvertiserApp from '@/components/advertiser/AdvertiserApp';
export default async function Page({params}:{params:Promise<{section:string}>}){const{section}=await params;return <AdvertiserApp section={section}/>}
