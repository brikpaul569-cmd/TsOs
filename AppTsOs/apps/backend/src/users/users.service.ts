import { Injectable, NotFoundException, Logger } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { User } from './schemas/user.schema';
import { Service as Trip } from '../services/schemas/service.schema';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
import * as fs from 'fs';
import * as path from 'path';

const logger = new Logger('UsersService');

const s3Client = process.env.AWS_S3_BUCKET ? new S3Client({ region: process.env.AWS_REGION }) : null;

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
  ) {}

  async getDriverProfile(userId: string) {
    const user = await this.userModel.findById(userId).select('-passwordHash').lean();
    if (!user) throw new NotFoundException('User not found');
    return user;
  }

  async updateDriverProfile(userId: string, dto: UpdateDriverDto) {
    const updated = await this.userModel.findByIdAndUpdate(userId, { $set: dto }, { new: true }).select('-passwordHash').lean();
    if (!updated) throw new NotFoundException('User not found');
    return updated;
  }

  async addDocuments(userId: string, files: Express.Multer.File[]) {
    const docs: DocumentRecord[] = [];

    for (const f of files) {
      let url = '';
      const filename = f.originalname || `file_${Date.now()}`;

      if (s3Client && process.env.AWS_S3_BUCKET) {
        try {
          const key = `drivers/${userId}/${Date.now()}_${filename}`;
          const put = new PutObjectCommand({
            Bucket: process.env.AWS_S3_BUCKET,
            Key: key,
            Body: f.buffer,
            ContentType: f.mimetype,
          });
          await s3Client.send(put);
          const region = process.env.AWS_REGION || 'us-east-1';
          url = `https://${process.env.AWS_S3_BUCKET}.s3.${region}.amazonaws.com/${key}`;
        } catch (err: unknown) {
          logger.error('Error uploading to S3', err instanceof Error ? err.stack : String(err));
        }
      }

      // Fallback to local storage if no S3 or upload failed
      if (!url) {
        try {
          const uploadsDir = path.join(process.cwd(), 'apps', 'backend', 'uploads');
          if (!fs.existsSync(uploadsDir)) fs.mkdirSync(uploadsDir, { recursive: true });
          const outName = `${Date.now()}_${filename}`;
          const outPath = path.join(uploadsDir, outName);
          fs.writeFileSync(outPath, f.buffer);
          url = `/uploads/${outName}`;
        } catch (err: unknown) {
          logger.error('Error writing file locally', err instanceof Error ? err.stack : String(err));
        }
      }

      docs.push({ filename, url, type: f.mimetype, uploadedAt: new Date(), verified: false });
    }

    const updated = await this.userModel.findByIdAndUpdate(userId, { $push: { documents: { $each: docs } } }, { new: true }).select('-passwordHash').lean();
    if (!updated) throw new NotFoundException('User not found');
    return updated;
  }

  async getDriverHistory(userId: string, limit = 20) {
    const trips = await this.serviceModel.find({ driverId: userId }).sort({ createdAt: -1 }).limit(limit).lean();
    return trips;
  }
}

