import { BadRequestException, ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { DocumentKind, ServiceStatus } from '@trasteos/shared';
import { randomUUID } from 'crypto';
import { Model } from 'mongoose';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { FileStorage, photoType } from '../storage/file-storage';
import { withoutMetadata } from '../storage/photo-metadata';
import { User } from '../users/schemas/user.schema';
import { UsersService } from '../users/users.service';
import { PhotoStage, Service } from './schemas/service.schema';
import { isAssignedDriver, isServiceOwner } from './service-access';
import { ServicesGateway } from './services.gateway';
import { ServicesService } from './services.service';

/** Per side and stage. */
const MAX_PHOTOS = 6;

/** To notice at home that something arrived broken. */
const AFTER_WINDOW_MS = 24 * 60 * 60 * 1000;

const folderOf = (serviceId: string) => `trips/${serviceId}`;

/** How the cargo looked before and after. They are proof, so nobody can replace or remove one. */
@Injectable()
export class TripPhotosService {
  constructor(
    @InjectModel(Service.name) private readonly serviceModel: Model<Service>,
    @InjectModel(User.name) private readonly userModel: Model<User>,
    private readonly storage: FileStorage,
    private readonly servicesService: ServicesService,
    private readonly usersService: UsersService,
    private readonly gateway: ServicesGateway,
  ) {}

  async add(serviceId: string, actor: AuthenticatedUser, content?: Buffer) {
    const service = await this.servicesService.findOne(serviceId);
    if (!isServiceOwner(actor, service) && !isAssignedDriver(actor, service)) {
      throw new ForbiddenException('Solo el cliente y el conductor pueden agregar fotos');
    }
    const type = content && photoType(content);
    if (!type) throw new BadRequestException('Envía una foto en formato JPG o PNG');
    if (await this.isClientGone(service.userId)) {
      throw new ConflictException('La cuenta del cliente ya no existe');
    }

    const stage = this.stageOf(service);
    const id = randomUUID();
    const url = this.storage.urlOf(folderOf(serviceId), id);
    // Recorded before it is stored: a file nobody knows about could never be deleted.
    const { matchedCount } = await this.serviceModel.updateOne(
      {
        _id: serviceId,
        status: service.status,
        // In the same write as the push, so that photos sent at once cannot go over the limit.
        $expr: {
          $lt: [{
            $size: {
              $filter: {
                input: { $ifNull: ['$photos', []] },
                cond: { $and: [{ $eq: ['$$this.stage', stage] }, { $eq: ['$$this.takenBy', actor.userId] }] },
              },
            },
          }, MAX_PHOTOS],
        },
      },
      { $push: { photos: { id, stage, url, takenBy: actor.userId, takenAt: new Date() } } },
    ).exec();
    if (!matchedCount) {
      throw new ConflictException(`Ya agregaste ${MAX_PHOTOS} fotos en este momento del trasteo, o el viaje avanzó`);
    }
    try {
      await this.storage.store(folderOf(serviceId), id, withoutMetadata(content), type);
    } catch (error) {
      // It may have been stored even so. If it cannot be deleted either, its record stays.
      await this.storage.delete(folderOf(serviceId), [url]);
      await this.serviceModel.updateOne({ _id: serviceId }, { $pull: { photos: { id } } }).exec();
      throw error;
    }
    // Checked after storing: a deletion that started before did not see this file, and may have
    // removed its record already. So the file goes by its own name.
    if (await this.isClientGone(service.userId)) {
      await this.storage.delete(folderOf(serviceId), [url]);
      await this.serviceModel.updateOne({ _id: serviceId }, { $pull: { photos: { id } } }).exec();
      throw new ConflictException('La cuenta del cliente ya no existe');
    }
    this.gateway.broadcastServiceUpdate(serviceId, { serviceId, status: service.status, event: 'photoAdded' });
    return this.list(serviceId);
  }

  async list(serviceId: string) {
    const service = await this.serviceModel.findById(serviceId).select('userId photos').lean().exec();
    return (service?.photos ?? []).map(({ id, stage, takenBy, takenAt }) => ({
      id, stage, byDriver: takenBy !== service!.userId, takenAt,
    }));
  }

  async read(serviceId: string, photoId: string, actor: AuthenticatedUser) {
    await this.servicesService.findOneForUser(serviceId, actor);
    const service = await this.serviceModel.findById(serviceId).select('photos').lean().exec();
    const url = service?.photos?.find(({ id }) => id === photoId)?.url;
    const content = url && (await this.storage.read(folderOf(serviceId), url));
    const type = content && photoType(content);
    if (!type) throw new NotFoundException('Photo not found');
    return { content, type };
  }

  /** So that the client recognizes who comes. */
  async readDriver(serviceId: string, actor: AuthenticatedUser) {
    const { driverId } = await this.servicesService.findOneForUser(serviceId, actor);
    if (!driverId) throw new NotFoundException('Photo not found');
    return this.usersService.readDocument(driverId, DocumentKind.PHOTO, { onlyAccepted: true });
  }

  /** They show the home of the client. The record goes after the files, so that a failure can be tried again. */
  async erase(clientId: string): Promise<void> {
    const trips = await this.serviceModel
      .find({ userId: clientId, 'photos.0': { $exists: true } }).select('photos').lean().exec();
    for (const { _id, photos } of trips) {
      await this.storage.delete(folderOf(String(_id)), photos!.map(({ url }) => url));
      await this.serviceModel.updateOne({ _id }, { $unset: { photos: 1 } }).exec();
    }
  }

  private async isClientGone(userId: string): Promise<boolean> {
    return !(await this.userModel.exists({ _id: userId, deletedAt: null }));
  }

  private stageOf({ status, completedAt }: Service): PhotoStage {
    if (status === ServiceStatus.DRIVER_ARRIVED || status === ServiceStatus.LOADING) return PhotoStage.BEFORE;
    if (status === ServiceStatus.UNLOADING) return PhotoStage.AFTER;
    if (status === ServiceStatus.COMPLETED && completedAt && Date.now() - completedAt.getTime() < AFTER_WINDOW_MS) {
      return PhotoStage.AFTER;
    }
    throw new ConflictException(
      status === ServiceStatus.COMPLETED
        ? 'Pasó más de un día desde la entrega. Si algo llegó mal, repórtalo'
        : 'Puedes agregar fotos al cargar y al entregar',
    );
  }
}
