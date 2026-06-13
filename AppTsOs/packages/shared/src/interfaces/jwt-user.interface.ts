import { UserRole } from '../enums/user-role.enum';

export interface JwtUser {
  userId: string;
  email: string;
  role: UserRole;
}
