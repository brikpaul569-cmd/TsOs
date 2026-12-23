import { ConflictException, ForbiddenException, Injectable, Logger, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Cron, CronExpression } from '@nestjs/schedule';
import { UserRole } from '@trasteos/shared';
import * as bcrypt from 'bcrypt';
import { randomUUID } from 'crypto';
import { Model } from 'mongoose';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { RatingsService } from '../services/ratings.service';
import { ReportsService } from '../services/reports.service';
import { ServicesService } from '../services/services.service';
import { TripPhotosService } from '../services/trip-photos.service';
import { User } from './schemas/user.schema';
import { UsersService } from './users.service';

/**
 * Deletes accounts in two steps. Closing is one write and cannot be undone: from then on nobody can
 * use the account. Erasing its data touches several places, so whatever fails is tried again later.
 */
@Injectable()
export class AccountService {
  private readonly logger = new Logger(AccountService.name);

  constructor(
    @InjectModel(User.name) private readonly userModel: Model<User>,
    private readonly usersService: UsersService,
    private readonly servicesService: ServicesService,
    private readonly ratingsService: RatingsService,
    private readonly reportsService: ReportsService,
    private readonly tripPhotosService: TripPhotosService,
  ) {}

  async changePhone(userId: string, phone: string): Promise<{ phone: string }> {
    const { matchedCount } = await this.userModel.updateOne({ _id: userId, deletedAt: null }, { $set: { phone } });
    if (!matchedCount) throw new NotFoundException('User not found');
    return { phone };
  }

  async places(userId: string) {
    return (await this.userModel.findById(userId).select('places').lean().exec())?.places ?? [];
  }

  async savePlaces(userId: string, places: NonNullable<User['places']>) {
    const { matchedCount } = await this.userModel.updateOne({ _id: userId, deletedAt: null }, { $set: { places } });
    if (!matchedCount) throw new NotFoundException('User not found');
    return places;
  }

  async delete({ userId, role }: AuthenticatedUser, password: string): Promise<{ deleted: true }> {
    // The last admin could not be replaced from the app.
    if (role === UserRole.ADMIN) {
      throw new ForbiddenException('Una cuenta de administrador no se puede eliminar desde la app');
    }
    const user = await this.userModel.findById(userId).select('+passwordHash').lean().exec();
    if (!user || !(await bcrypt.compare(password, user.passwordHash))) {
      // Not 401: the session is valid.
      throw new ForbiddenException('La contraseña no es correcta');
    }
    if (await this.servicesService.isOnTrip(userId)) {
      throw new ConflictException('Tienes un trasteo en curso. Podrás eliminar tu cuenta cuando termine.');
    }

    const { modifiedCount } = await this.userModel.updateOne(
      { _id: userId, deletedAt: null, ...this.servicesService.notReserved() },
      { $set: { deletedAt: new Date(), available: false, isApproved: false, isActiveDriver: false } },
    );
    if (!modifiedCount) {
      throw new ConflictException('Estás tomando un trasteo en este momento. Intenta de nuevo en un minuto.');
    }

    await this.erase(userId, role).catch((err: Error) =>
      this.logger.error(`[account] ${userId} closed but not erased yet: ${err.message}`));
    return { deleted: true };
  }

  /** For those cut short by a restart, or by a storage or database failure. */
  @Cron(CronExpression.EVERY_MINUTE)
  async finishInterrupted(): Promise<void> {
    const pending = await this.userModel
      .find({ deletedAt: { $lt: new Date(Date.now() - 60_000) }, erasedAt: null })
      // Those that keep failing, such as with unreachable storage, must not hold back the rest.
      .sort({ eraseTriedAt: 1 }).select('role').limit(20).lean().exec();
    for (const { _id, role } of pending) {
      await this.erase(String(_id), role).catch((err: Error) =>
        this.logger.error(`[account] ${_id} still not erased: ${err.message}`));
    }
  }

  /** Every step can be repeated. Who they are goes first, whatever happens to the rest. */
  private async erase(userId: string, role: UserRole): Promise<void> {
    await this.userModel.updateOne(
      { _id: userId, deletedAt: { $ne: null } },
      {
        $set: {
          name: 'Usuario eliminado',
          // Unique and impossible to guess, or someone could register it first and block this.
          email: `${randomUUID()}@deleted.invalid`,
          passwordHash: 'deleted',
          rating: 0,
          lastLocation: { type: 'Point', coordinates: [0, 0] },
          eraseTriedAt: new Date(),
        },
        $unset: {
          phone: 1, vehicle: 1, vehicleType: 1, vehiclePlate: 1, vehicleBrand: 1, vehicleColor: 1, cargoCapacity: 1, reservedAt: 1,
          places: 1,
        },
      },
    );
    await this.servicesService.leaveAllTrips({ userId, role });
    await this.servicesService.eraseTraces(userId);
    await this.ratingsService.eraseComments(userId);
    await this.reportsService.eraseDetails(userId);
    await this.tripPhotosService.erase(userId);
    await this.usersService.deleteDocuments(userId);
    await this.userModel.updateOne({ _id: userId }, { $set: { erasedAt: new Date() } });
  }
}
