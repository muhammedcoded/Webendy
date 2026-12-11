export type AppRole =
  | 'customer'
  | 'tasker'
  | 'advertiser'
  | 'finance_admin'
  | 'manager'
  | 'support_admin'
  | 'task_uploader'
  | 'super_admin';

export const STAFF_ROLES: AppRole[] = ['finance_admin', 'manager', 'support_admin', 'task_uploader', 'super_admin'];
export const PUBLIC_SIGNUP_ROLES: AppRole[] = ['tasker', 'advertiser'];

export function isStaffRole(role: string | null | undefined): boolean {
  return !!role && STAFF_ROLES.includes(role as AppRole);
}

export function roleHome(role: string | null | undefined): string {
  if (role === 'advertiser') return '/advertiser';
  if (role === 'task_uploader') return '/backoffice/tasks';
  if (isStaffRole(role)) return role === 'finance_admin' ? '/backoffice/finance' : '/backoffice';
  return '/dashboard';
}
