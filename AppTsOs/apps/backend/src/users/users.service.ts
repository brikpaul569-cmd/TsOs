import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { User } from './schemas/user.schema';
import { Service as Trip } from '../services/schemas/service.schema';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { ConfigService } from '@nestjs/config';
import { UserRole } from '@trasteos/shared';
import { S3Client, PutObjectCommand } from '@aws-sdk/client-s3';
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

  getPendingDrivers() {
    return this.userModel
      .find({ role: UserRole.DRIVER, isApproved: false })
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
    const updated = await this.userModel.findByIdAndUpdate(userId, { $set: dto }, { new: true }).select('-passwordHash').lean();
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

    const updated = await this.userModel.findByIdAndUpdate(userId, { $push: { documents: { $each: docs } } }, { new: true }).select('-passwordHash').lean();
    if (!updated) throw new NotFoundException('User not found');
    return updated;
  }

  async getDriverHistory(userId: string, limit = 20) {
    const trips = await this.serviceModel.find({ driverId: userId }).sort({ createdAt: -1 }).limit(limit).lean();
    return trips;
  }
}

