import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { User } from './schemas/user.schema';
import { Service as Trip } from '../services/schemas/service.schema';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { DocumentKind, DocumentProblem, UserRole } from '@trasteos/shared';
import { FileStorage, photoType } from '../storage/file-storage';
import { withoutMetadata } from '../storage/photo-metadata';
import * as path from 'path';

interface DocumentRecord {
  filename: string;
  url: string;
  type: string;
  uploadedAt: Date;
  verified: boolean;
}

const folderOf = (userId: string) => `drivers/${userId}`;

@Injectable()
export class UsersService {
  constructor(
    @InjectModel(User.name) private userModel: Model<User>,
    @InjectModel(Trip.name) private serviceModel: Model<Trip>,
    private storage: FileStorage,
  ) {}

  listDrivers(isApproved: boolean) {
    return this.userModel
      .find({ role: UserRole.DRIVER, isApproved, deletedAt: null })
      .select('-passwordHash')
      .sort({ createdAt: 1 })
      .lean()
      .exec();
  }

  async getDriverProfile(userId: string) {
    const user = await this.userModel.findById(userId).select('-passwordHash').lean();
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async updateDriverProfile(userId: string, dto: UpdateDriverDto) {
    const updated = await this.userModel.findOneAndUpdate({ _id: userId, deletedAt: null }, { $set: dto }, { new: true }).select('-passwordHash').lean();
    if (!updated) throw new NotFoundException('User not found');
    return updated;
  }

  async addDocuments(userId: string, files: Express.Multer.File[]) {
    const docs: DocumentRecord[] = [];
    for (const f of files) {
      const filename = path.basename(f.originalname || 'file').replace(/[^\w.-]/g, '_');
      const url = await this.storage.store(folderOf(userId), `${Date.now()}_${filename}`, f.buffer, f.mimetype);
      docs.push({ filename, url, type: f.mimetype, uploadedAt: new Date(), verified: false });
    }

    const updated = await this.userModel.findOneAndUpdate({ _id: userId, deletedAt: null }, { $push: { documents: { $each: docs } } }, { new: true }).select('-passwordHash').lean();
    if (!updated) {
      // The account was deleted during the upload: nothing else would ever remove these.
      await this.storage.delete(folderOf(userId), docs.map(({ url }) => url));
      throw new NotFoundException('User not found');
    }
    return updated;
  }

  /** Stores the photo of one required document over the previous one. Returns the ones sent so far. */
  async setDocument(userId: string, kind: DocumentKind, content?: Buffer) {
    const type = content && photoType(content);
    if (!type) throw new BadRequestException('Envía una foto en formato JPG o PNG');

    const url = await this.storage.store(folderOf(userId), this.documentName(userId, kind), withoutMetadata(content), type);
    const record = { kind, filename: kind, url, type, uploadedAt: new Date(), verified: false };
    const others = { $filter: { input: { $ifNull: ['$documents', []] }, cond: { $ne: ['$$this.kind', kind] } } };
    const updated = await this.userModel
      .findOneAndUpdate(
        { _id: userId, deletedAt: null },
        // One write, so that documents sent at the same time do not erase each other.
        [{ $set: { documents: { $concatArrays: [others, [{ $literal: record }]] } } }],
        { new: true, updatePipeline: true },
      )
      .select('documents')
      .lean()
      .exec();
    if (!updated) {
      // The account was deleted during the upload: nothing else would ever remove it.
      await this.storage.delete(folderOf(userId), [url]);
      throw new NotFoundException('User not found');
    }
    return (updated.documents ?? [])
      .filter((document) => document.kind)
      .map((document) => ({ kind: document.kind, uploadedAt: document.uploadedAt }));
  }

  /** `uploadedAt` tells which photo was reviewed: a newer one has not been seen. */
  async reportDocumentProblem(driverId: string, kind: DocumentKind, problem: DocumentProblem, uploadedAt: Date) {
    const { matchedCount } = Types.ObjectId.isValid(driverId)
      ? await this.userModel.updateOne(
        { _id: driverId, role: UserRole.DRIVER, deletedAt: null, documents: { $elemMatch: { kind, uploadedAt } } },
        { $set: { 'documents.$.problem': problem } },
      ).exec()
      : { matchedCount: 0 };
    if (!matchedCount) {
      throw new ConflictException('El conductor ya cambió esta foto. Actualiza la lista para ver la nueva');
    }
    return { kind, problem };
  }

  /** With `onlyAccepted`, one that was sent back does not count. */
  async readDocument(
    driverId: string,
    kind: DocumentKind,
    { onlyAccepted = false } = {},
  ): Promise<{ content: Buffer; type: string }> {
    const user = Types.ObjectId.isValid(driverId)
      ? await this.userModel
        .findOne({ _id: driverId, role: UserRole.DRIVER, deletedAt: null })
        .select('documents')
        .lean()
        .exec()
      : null;
    const url = user?.documents?.find((document) => document.kind === kind && !(onlyAccepted && document.problem))?.url;
    const content = url && (await this.storage.read(folderOf(driverId), url));
    const type = content && photoType(content);
    if (!type) throw new NotFoundException('Document not found');
    return { content, type };
  }

  private documentName(userId: string, kind: DocumentKind): string {
    // Always the same, so that a replaced photo is never left behind.
    return `${userId}_${kind}`;
  }

  /** The record goes after the files, so that a failure leaves what is needed to try again. */
  async deleteDocuments(userId: string): Promise<void> {
    const user = await this.userModel.findById(userId).select('role documents').lean().exec();
    const urls = new Set((user?.documents ?? []).map(({ url }) => url));
    if (user?.role === UserRole.DRIVER) {
      // A photo may have been stored just before the database failed to record it.
      for (const kind of Object.values(DocumentKind)) urls.add(this.storage.urlOf(folderOf(userId), this.documentName(userId, kind)));
    }
    if (!urls.size) return;
    await this.storage.delete(folderOf(userId), [...urls]);
    await this.userModel.updateOne({ _id: userId }, { $set: { documents: [] } });
  }

  async getDriverHistory(userId: string, limit = 20) {
    const trips = await this.serviceModel.find({ driverId: userId }).sort({ createdAt: -1 }).limit(limit).lean();
    return trips;
  }
}

