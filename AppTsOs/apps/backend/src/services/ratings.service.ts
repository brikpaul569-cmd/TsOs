import { ConflictException, ForbiddenException, Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { ServiceStatus, normalizeServiceStatus } from '@trasteos/shared';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { User } from '../users/schemas/user.schema';
import { RateServiceDto } from './dto/rate-service.dto';
import { Rating } from './schemas/rating.schema';
import { Service } from './schemas/service.schema';
import { isAssignedDriver, isServiceOwner } from './service-access';

@Injectable()
export class RatingsService {
  constructor(
    @InjectModel(Rating.name)
    private readonly ratingModel: Model<Rating>,
    @InjectModel(User.name)
    private readonly userModel: Model<User>,
  ) {}

  /** The first rating of each side stays; repeating the request returns it. */
  async rate(service: Service, actor: AuthenticatedUser, { stars, tags, comment }: RateServiceDto) {
    const isOwner = isServiceOwner(actor, service);
    if (!isOwner && !isAssignedDriver(actor, service)) {
      throw new ForbiddenException('Solo el cliente y el conductor pueden calificar este trasteo');
    }
    const toUserId = isOwner ? service.driverId : service.userId;
    if (normalizeServiceStatus(service.status) !== ServiceStatus.COMPLETED || !toUserId) {
      throw new ConflictException('Podrás calificar cuando termine el trasteo');
    }

    const key = { serviceId: String(service._id), fromUserId: actor.userId };
    const rating = await this.ratingModel.findOneAndUpdate(
      key,
      { $setOnInsert: { ...key, toUserId, stars, tags: tags ?? [], ...(comment ? { comment } : {}) } },
      { new: true, upsert: true },
    ).exec();
    // Checked after saving: a deletion that started before did not see this comment.
    if (rating.comment && await this.userModel.exists({ _id: { $in: [actor.userId, toUserId] }, deletedAt: { $ne: null } })) {
      await this.ratingModel.updateOne({ _id: rating._id }, { $unset: { comment: 1 } });
    }
    await this.refreshAverage(toUserId);
    return { stars: rating.stars };
  }

  async starsGivenBy(userId: string, serviceId: string): Promise<number | null> {
    const rating = await this.ratingModel.findOne({ serviceId, fromUserId: userId }).select('stars').lean().exec();
    return rating?.stars ?? null;
  }

  /** What they wrote and what was written about them. The stars stay: they are part of others' averages. */
  async eraseComments(userId: string): Promise<void> {
    await this.ratingModel.updateMany(
      { $or: [{ fromUserId: userId }, { toUserId: userId }] },
      { $unset: { comment: 1 } },
    );
  }

  /** Recomputed from every rating, so a failed or repeated update corrects itself. */
  private async refreshAverage(userId: string): Promise<void> {
    const [result] = await this.ratingModel.aggregate<{ average: number }>([
      { $match: { toUserId: userId } },
      { $group: { _id: null, average: { $avg: '$stars' } } },
    ]);
    if (result) {
      await this.userModel.updateOne({ _id: userId, deletedAt: null }, { $set: { rating: Math.round(result.average * 100) / 100 } }).exec();
    }
  }
}
