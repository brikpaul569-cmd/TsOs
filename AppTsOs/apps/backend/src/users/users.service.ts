import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { User } from './schemas/user.schema';
import { Service as Trip } from '../services/schemas/service.schema';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { ConfigService } from '@nestjs/config';
import { DocumentKind, DocumentProblem, UserRole } from '@trasteos/shared';
import { DeleteObjectCommand, GetObjectCommand, S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import * as fs from 'fs';
import * as path from 'path';

interface DocumentRecord {
  filename: string;
  url: string;
  type: string;
  uploadedAt: Date;
  verified: boolean;
}

/** From its first bytes: the type a request declares proves nothing. */
function photoType(content: Buffer): string | null {
  if (content.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return 'image/jpeg';
  if (content.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  return null;
}

@Injectable()
export class UsersService {
  constructor(
    @InjectModel(User.name) private userModel: Model<User>,
    @InjectModel(Trip.name) private serviceModel: Model<Trip>,
    private configService: ConfigService,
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
      const url = await this.storeFile(userId, `${Date.now()}_${filename}`, f.buffer, f.mimetype);
      docs.push({ filename, url, type: f.mimetype, uploadedAt: new Date(), verified: false });
    }

    const updated = await this.userModel.findOneAndUpdate({ _id: userId, deletedAt: null }, { $push: { documents: { $each: docs } } }, { new: true }).select('-passwordHash').lean();
    if (!updated) {
      // The account was deleted during the upload: nothing else would ever remove these.
      await this.deleteFiles(userId, docs.map(({ url }) => url));
      throw new NotFoundException('User not found');
    }
    return updated;
  }

  /** Stores the photo of one required document over the previous one. Returns the ones sent so far. */
  async setDocument(userId: string, kind: DocumentKind, content?: Buffer) {
    const type = content && photoType(content);
    if (!type) throw new BadRequestException('Envía una foto en formato JPG o PNG');

    const url = await this.storeFile(userId, this.documentName(userId, kind), content, type);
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
      await this.deleteFiles(userId, [url]);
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

  async readDocument(driverId: string, kind: DocumentKind): Promise<{ content: Buffer; type: string }> {
    const user = Types.ObjectId.isValid(driverId)
      ? await this.userModel
        .findOne({ _id: driverId, role: UserRole.DRIVER, deletedAt: null })
        .select('documents')
        .lean()
        .exec()
      : null;
    const url = user?.documents?.find((document) => document.kind === kind)?.url;
    const content = url && (await this.readFile(driverId, url));
    const type = content && photoType(content);
    if (!type) throw new NotFoundException('Document not found');
    return { content, type };
  }

  /** Returns where it was left: S3 when configured, or the local disk for development. */
  private async storeFile(userId: string, name: string, content: Buffer, type: string): Promise<string> {
    const url = this.fileUrl(userId, name);
    if (!url.startsWith('/uploads/')) {
      const { bucket, region, key } = this.s3Location(userId, url);
      // A failure is reported instead of falling back to a disk that may not last.
      await new S3Client({ region }).send(
        new PutObjectCommand({ Bucket: bucket, Key: key, Body: content, ContentType: type }),
      );
      return url;
    }
    const uploadsDir = path.join(process.cwd(), 'uploads');
    await fs.promises.mkdir(uploadsDir, { recursive: true });
    await fs.promises.writeFile(path.join(uploadsDir, name), content);
    return url;
  }

  private fileUrl(userId: string, name: string): string {
    // Read per call: at import time ConfigModule has not loaded the .env file yet.
    const bucket = this.configService.get<string>('AWS_S3_BUCKET');
    const region = this.configService.get<string>('AWS_REGION') || 'us-east-1';
    return bucket ? `https://${bucket}.s3.${region}.amazonaws.com/drivers/${userId}/${name}` : `/uploads/${name}`;
  }

  /** Null if the file is no longer there. */
  private async readFile(userId: string, url: string): Promise<Buffer | null> {
    try {
      if (url.startsWith('/uploads/')) {
        return await fs.promises.readFile(path.join(process.cwd(), 'uploads', path.basename(url)));
      }
      const { bucket, region, key } = this.s3Location(userId, url);
      const { Body } = await new S3Client({ region }).send(new GetObjectCommand({ Bucket: bucket, Key: key }));
      return Body ? Buffer.from(await Body.transformToByteArray()) : null;
    } catch (error) {
      const { code, name } = error as { code?: string; name?: string };
      if (code === 'ENOENT' || name === 'NoSuchKey') return null;
      throw error;
    }
  }

  private s3Location(userId: string, url: string) {
    const { hostname, pathname } = new URL(url);
    const [, bucket, region] = hostname.match(/^(.+)\.s3\.(.+)\.amazonaws\.com$/) ?? [];
    const key = decodeURIComponent(pathname.slice(1));
    if (!bucket || !key.startsWith(`drivers/${userId}/`)) {
      throw new Error('A document is stored somewhere unexpected');
    }
    return { bucket, region, key };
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
      for (const kind of Object.values(DocumentKind)) urls.add(this.fileUrl(userId, this.documentName(userId, kind)));
    }
    if (!urls.size) return;
    await this.deleteFiles(userId, [...urls]);
    await this.userModel.updateOne({ _id: userId }, { $set: { documents: [] } });
  }

  private async deleteFiles(userId: string, urls: string[]): Promise<void> {
    for (const url of urls) {
      if (url.startsWith('/uploads/')) {
        await fs.promises.rm(path.join(process.cwd(), 'uploads', path.basename(url)), { force: true });
        continue;
      }
      const { bucket, region, key } = this.s3Location(userId, url);
      await new S3Client({ region }).send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
    }
  }

  async getDriverHistory(userId: string, limit = 20) {
    const trips = await this.serviceModel.find({ driverId: userId }).sort({ createdAt: -1 }).limit(limit).lean();
    return trips;
  }
}

