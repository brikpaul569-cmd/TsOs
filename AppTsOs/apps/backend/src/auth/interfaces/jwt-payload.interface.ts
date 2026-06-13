import { UserRole } from '@trasteos/shared';

export interface JwtPayload extends Record<string, any> {
  sub: string;
  email: string;
  role: UserRole;
}

