import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DeleteObjectCommand, GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import * as fs from 'fs';
import * as path from 'path';

export const MAX_PHOTO_BYTES = 10 * 1024 * 1024;

/** From its first bytes: the type a request declares proves nothing. */
export function photoType(content: Buffer): string | null {
  if (content.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return 'image/jpeg';
  if (content.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  return null;
}

/**
 * Private files: S3 when configured, or the local disk for development. `folder` is whose they are,
 * such as `drivers/<id>`; a file recorded under another one is never read nor deleted.
 */
@Injectable()
export class FileStorage {
  constructor(private readonly configService: ConfigService) {}

  urlOf(folder: string, name: string): string {
    // Read per call: at import time ConfigModule has not loaded the .env file yet.
    const bucket = this.configService.get<string>('AWS_S3_BUCKET');
    const region = this.configService.get<string>('AWS_REGION') || 'us-east-1';
    return bucket ? `https://${bucket}.s3.${region}.amazonaws.com/${folder}/${name}` : `/uploads/${name}`;
  }

  /** Returns where it was left. */
  async store(folder: string, name: string, content: Buffer, type: string): Promise<string> {
    const url = this.urlOf(folder, name);
    if (!url.startsWith('/uploads/')) {
      const { bucket, region, key } = this.s3Location(folder, url);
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

  /** Null if the file is no longer there. */
  async read(folder: string, url: string): Promise<Buffer | null> {
    try {
      if (url.startsWith('/uploads/')) {
        return await fs.promises.readFile(path.join(process.cwd(), 'uploads', path.basename(url)));
      }
      const { bucket, region, key } = this.s3Location(folder, url);
      const { Body } = await new S3Client({ region }).send(new GetObjectCommand({ Bucket: bucket, Key: key }));
      return Body ? Buffer.from(await Body.transformToByteArray()) : null;
    } catch (error) {
      const { code, name } = error as { code?: string; name?: string };
      if (code === 'ENOENT' || name === 'NoSuchKey') return null;
      throw error;
    }
  }

  async delete(folder: string, urls: string[]): Promise<void> {
    for (const url of urls) {
      if (url.startsWith('/uploads/')) {
        await fs.promises.rm(path.join(process.cwd(), 'uploads', path.basename(url)), { force: true });
        continue;
      }
      const { bucket, region, key } = this.s3Location(folder, url);
      await new S3Client({ region }).send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
    }
  }

  private s3Location(folder: string, url: string) {
    const { hostname, pathname } = new URL(url);
    const [, bucket, region] = hostname.match(/^(.+)\.s3\.(.+)\.amazonaws\.com$/) ?? [];
    const key = decodeURIComponent(pathname.slice(1));
    if (!bucket || !key.startsWith(`${folder}/`)) {
      throw new Error('A file is stored somewhere unexpected');
    }
    return { bucket, region, key };
  }
}
