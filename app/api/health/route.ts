import { NextResponse } from 'next/server';
export const dynamic = 'force-dynamic';
export async function GET() {
  return NextResponse.json({ status: 'ok', service: 'webendy', timestamp: new Date().toISOString() });
}
