import { ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { User } from '../users/schemas/user.schema';
import { CreateReportDto } from './dto/report.dto';
import { Report } from './schemas/report.schema';
import { Service } from './schemas/service.schema';
import { isAssignedDriver, isServiceOwner } from './service-access';

@Injectable()
export class ReportsService {
  constructor(
    @InjectModel(Report.name)
    private readonly reportModel: Model<Report>,
    @InjectModel(User.name)
    private readonly userModel: Model<User>,
    @InjectModel(Service.name)
    private readonly serviceModel: Model<Service>,
  ) {}

  /** A second report about the same trip replaces the first and opens it again. */
  async create(service: Service, actor: AuthenticatedUser, { reason, details }: CreateReportDto) {
    const isOwner = isServiceOwner(actor, service);
    if (!isOwner && !isAssignedDriver(actor, service)) {
      throw new ForbiddenException('Solo el cliente y el conductor pueden reportar este trasteo');
    }
    const otherId = isOwner ? service.driverId : service.userId;
    if (!otherId) {
      throw new ConflictException('Este trasteo todavía no tiene conductor');
    }
    const key = { serviceId: String(service._id), reporterId: actor.userId };
    const said = details?.trim();
    await this.reportModel.updateOne(
      key,
      {
        $set: { reporterRole: actor.role, otherId, reason, reportedAt: new Date(), ...(said ? { details: said } : {}) },
        $unset: { resolvedAt: 1, ...(said ? {} : { details: 1 }) },
      },
      { upsert: true, runValidators: true },
    ).exec();
    // Checked after saving: a deletion that started before did not see this report.
    if (await this.userModel.exists({ _id: actor.userId, deletedAt: { $ne: null } })) {
      await this.eraseDetails(actor.userId);
    }
    return { reported: true };
  }

  async isOpen(serviceId: string, reporterId: string): Promise<boolean> {
    return !!(await this.reportModel.exists({ serviceId, reporterId, resolvedAt: null }));
  }

  /** The oldest first, with whom to call about each. */
  async listOpen() {
    const reports = await this.reportModel.find({ resolvedAt: null }).sort({ reportedAt: 1 }).limit(100).lean().exec();
    const people = await this.userModel
      .find({ _id: { $in: reports.flatMap((report) => [report.reporterId, report.otherId]) } })
      .select('name phone')
      .lean()
      .exec();
    const trips = await this.serviceModel
      .find({ _id: { $in: reports.map((report) => report.serviceId) } })
      .select('originAddress destinationAddress')
      .lean()
      .exec();
    const person = (id: string) => {
      const found = people.find((user) => String(user._id) === id);
      return { name: found?.name ?? 'Usuario eliminado', phone: found?.phone };
    };
    return reports.map(({ reporterId, otherId, ...report }) => {
      const trip = trips.find((service) => String(service._id) === report.serviceId);
      return {
        ...report,
        reporter: person(reporterId),
        other: person(otherId),
        originAddress: trip?.originAddress,
        destinationAddress: trip?.destinationAddress,
      };
    });
  }

  /** `reportedAt` tells which report was seen: a newer one replaces it under the same id. */
  async resolve(id: string, reportedAt: Date) {
    const found = Types.ObjectId.isValid(id)
      && await this.reportModel.exists({ _id: id });
    if (!found) throw new NotFoundException('Report not found');
    const { matchedCount } = await this.reportModel
      .updateOne({ _id: id, reportedAt }, { $set: { resolvedAt: new Date() } }).exec();
    if (!matchedCount) {
      throw new ConflictException('Escribieron algo nuevo en este reporte. Actualiza la lista para verlo');
    }
    return { resolved: true };
  }

  /** What they wrote may tell who they are. That there was a problem stays. */
  async eraseDetails(reporterId: string): Promise<void> {
    await this.reportModel.updateMany({ reporterId }, { $unset: { details: 1 } }).exec();
  }
}
