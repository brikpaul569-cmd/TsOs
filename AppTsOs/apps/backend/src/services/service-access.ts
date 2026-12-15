import { UserRole } from '@trasteos/shared';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';

/** Minimal shape needed to decide who may see or act on a service. */
export interface ServiceParticipants {
  userId?: string | null;
  driverId?: string | null;
}

export const isAdmin = (actor: AuthenticatedUser): boolean => actor.role === UserRole.ADMIN;

export const isServiceOwner = (actor: AuthenticatedUser, service: ServiceParticipants): boolean =>
  !!service.userId && String(service.userId) === actor.userId;

export const isAssignedDriver = (actor: AuthenticatedUser, service: ServiceParticipants): boolean =>
  actor.role === UserRole.DRIVER && !!service.driverId && String(service.driverId) === actor.userId;

/** Admins, the client who owns the service and its assigned driver may see it. */
export const canViewService = (actor: AuthenticatedUser, service: ServiceParticipants): boolean =>
  isAdmin(actor) || isServiceOwner(actor, service) || isAssignedDriver(actor, service);
