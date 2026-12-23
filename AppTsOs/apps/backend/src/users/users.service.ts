import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { User } from './schemas/user.schema';
import { Service as Trip } from '../services/schemas/service.schema';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { ConfigService } from '@nestjs/config';
import { UserRole } from '@trasteos/shared';
import { DeleteObjectCommand, S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import * as fs from 'fs';
import * as path from 'path';

interface DocumentRecord {
  filename: string;
  url: string;
  type: string;
  uploadedAt: Date;
  verified: boolean;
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
    // Read per call: at import time ConfigModule has not loaded the .env file yet.
    const bucket = this.configService.get<string>('AWS_S3_BUCKET');
    const region = this.configService.get<string>('AWS_REGION') || 'us-east-1';
    const s3Client = bucket ? new S3Client({ region }) : null;

    for (const f of files) {
      const filename = path.basename(f.originalname || 'file').replace(/[^\w.-]/g, '_');
      let url = '';

      if (s3Client) {
        const key = `drivers/${userId}/${Date.now()}_${filename}`;
        const put = new PutObjectCommand({
          Bucket: bucket,
          Key: key,
          Body: f.buffer,
          ContentType: f.mimetype,
        });
        // ponytail: S3 failure lanza explícitamente en lugar de caer silencioso a local.
        // ceiling: si se requiere fallback local en producción, añadir try/catch aquí.
        // upgrade: cuando AWS_S3_BUCKET esté configurado en Render, esto es el camino principal.
        await s3Client.send(put);
        url = `https://${bucket}.s3.${region}.amazonaws.com/${key}`;
      } else {
        // Almacenamiento local — solo para desarrollo sin S3.
        // ponytail: fs.promises.writeFile en lugar de writeFileSync; no bloquea el event loop.
        const uploadsDir = path.join(process.cwd(), 'uploads');
        await fs.promises.mkdir(uploadsDir, { recursive: true });
        const outName = `${Date.now()}_${filename}`;
        await fs.promises.writeFile(path.join(uploadsDir, outName), f.buffer);
        url = `/uploads/${outName}`;
      }

      if (!url) throw new BadRequestException(`No se pudo almacenar el archivo: ${filename}`);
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

  /** The record goes after the files, so that a failure leaves what is needed to try again. */
  async deleteDocuments(userId: string): Promise<void> {
    const user = await this.userModel.findById(userId).select('documents').lean().exec();
    if (!user?.documents?.length) return;
    await this.deleteFiles(userId, user.documents.map(({ url }) => url));
    await this.userModel.updateOne({ _id: userId }, { $set: { documents: [] } });
  }

  private async deleteFiles(userId: string, urls: string[]): Promise<void> {
    for (const url of urls) {
      if (url.startsWith('/uploads/')) {
        await fs.promises.rm(path.join(process.cwd(), 'uploads', path.basename(url)), { force: true });
        continue;
      }
      const { hostname, pathname } = new URL(url);
      const [, bucket, region] = hostname.match(/^(.+)\.s3\.(.+)\.amazonaws\.com$/) ?? [];
      const key = decodeURIComponent(pathname.slice(1));
      if (!bucket || !key.startsWith(`drivers/${userId}/`)) {
        throw new Error('A document is stored somewhere unexpected');
      }
      await new S3Client({ region }).send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
    }
  }

  async getDriverHistory(userId: string, limit = 20) {
    const trips = await this.serviceModel.find({ driverId: userId }).sort({ createdAt: -1 }).limit(limit).lean();
    return trips;
  }
}

