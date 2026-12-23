import { DeleteObjectCommand, GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { DocumentKind } from '@trasteos/shared';
import { FileStorage } from '../storage/file-storage';
import { UsersService } from './users.service';

describe('UsersService documents in S3', () => {
  let documents: { url: string }[];
  let send: jest.SpyInstance;
  let service: UsersService;
  const lean = (value: unknown) => ({ select: () => ({ lean: () => ({ exec: async () => value }) }) });
  const updateOne = jest.fn();
  const driverId = '66a1f0c266a1f0c266a1f0c2';
  const photo = Buffer.from([0xff, 0xd8, 0xff, 0xe0]);
  let accountOpen: boolean;

  beforeEach(() => {
    documents = [];
    accountOpen = true;
    updateOne.mockClear();
    send = jest.spyOn(S3Client.prototype, 'send').mockImplementation(async () => ({}));
    const userModel = {
      findOneAndUpdate: (_filter: unknown, update: any) => {
        if (Array.isArray(update)) {
          documents = [update[0].$set.documents.$concatArrays[1][0].$literal];
          return lean(accountOpen ? { documents } : null);
        }
        documents.push(...update.$push.documents.$each);
        return { select: () => ({ lean: async () => ({ documents }) }) };
      },
      findOne: () => lean({ documents }),
      findById: () => lean({ documents }),
      updateOne,
    };
    const config = { get: (key: string) => ({ AWS_S3_BUCKET: 'my.docs', AWS_REGION: 'sa-east-1' })[key] };
    service = new UsersService(userModel as any, {} as any, new FileStorage(config as any));
  });

  afterEach(() => jest.restoreAllMocks());

  it('deletes exactly the objects it uploaded', async () => {
    await service.addDocuments('u1', [{ originalname: 'cédula 1.pdf', buffer: Buffer.from('x'), mimetype: 'application/pdf' } as any]);
    await service.deleteDocuments('u1');
    const [put, del] = send.mock.calls.map(([command]) => command);
    expect(put).toBeInstanceOf(PutObjectCommand);
    expect(del).toBeInstanceOf(DeleteObjectCommand);
    expect(del.input).toEqual({ Bucket: put.input.Bucket, Key: put.input.Key });
    expect(await (send.mock.contexts[1] as S3Client).config.region()).toBe('sa-east-1');
    expect(updateOne).toHaveBeenCalledWith({ _id: 'u1' }, { $set: { documents: [] } });
  });

  it('reads back the photo it stored, and says when it is gone', async () => {
    await service.setDocument(driverId, DocumentKind.SOAT, photo);
    send.mockResolvedValueOnce({ Body: { transformToByteArray: async () => new Uint8Array(photo) } });
    expect(await service.readDocument(driverId, DocumentKind.SOAT)).toEqual({ content: photo, type: 'image/jpeg' });
    const [put, get] = send.mock.calls.map(([command]) => command);
    expect(get).toBeInstanceOf(GetObjectCommand);
    expect(get.input).toEqual({ Bucket: put.input.Bucket, Key: put.input.Key });

    send.mockRejectedValueOnce(Object.assign(new Error('gone'), { name: 'NoSuchKey' }));
    await expect(service.readDocument(driverId, DocumentKind.SOAT)).rejects.toThrow('Document not found');
    send.mockRejectedValueOnce(new Error('no network'));
    await expect(service.readDocument(driverId, DocumentKind.SOAT)).rejects.toThrow('no network');
  });

  it('removes a photo that arrives after the account was deleted', async () => {
    accountOpen = false;
    await expect(service.setDocument(driverId, DocumentKind.SOAT, photo)).rejects.toThrow('User not found');
    const [put, del] = send.mock.calls.map(([command]) => command);
    expect(del).toBeInstanceOf(DeleteObjectCommand);
    expect(del.input.Key).toBe(put.input.Key);
  });

  it('erases the photos of a driver even if the database never recorded them', async () => {
    jest.spyOn((service as any).userModel, 'findById').mockReturnValue(lean({ role: 'DRIVER', documents: [] }));
    jest.spyOn((service as any).userModel, 'findOneAndUpdate').mockImplementationOnce(() => { throw new Error('no database'); });
    await expect(service.setDocument(driverId, DocumentKind.SOAT, photo)).rejects.toThrow('no database');
    await service.deleteDocuments(driverId);
    const [put, ...deleted] = send.mock.calls.map(([command]) => command);
    expect(deleted.map(({ input }) => input.Key)).toContain(put.input.Key);
  });

  it.each([
    ['another user', 'https://my.docs.s3.sa-east-1.amazonaws.com/drivers/u2/1_a.pdf'],
    ['another site', 'https://example.com/drivers/u1/1_a.pdf'],
  ])('does not touch a file of %s, nor forgets it', async (_name, url) => {
    documents.push({ url });
    await expect(service.deleteDocuments('u1')).rejects.toThrow();
    expect(send).not.toHaveBeenCalled();
    expect(updateOne).not.toHaveBeenCalled();
  });
});
