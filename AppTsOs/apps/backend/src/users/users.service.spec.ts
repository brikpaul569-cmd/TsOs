import { DeleteObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { UsersService } from './users.service';

describe('UsersService documents in S3', () => {
  let documents: { url: string }[];
  let send: jest.SpyInstance;
  let service: UsersService;
  const lean = (value: unknown) => ({ select: () => ({ lean: () => ({ exec: async () => value }) }) });
  const updateOne = jest.fn();

  beforeEach(() => {
    documents = [];
    updateOne.mockClear();
    send = jest.spyOn(S3Client.prototype, 'send').mockImplementation(async () => ({}));
    const userModel = {
      findOneAndUpdate: (_filter: unknown, update: any) => {
        documents.push(...update.$push.documents.$each);
        return { select: () => ({ lean: async () => ({ documents }) }) };
      },
      findById: () => lean({ documents }),
      updateOne,
    };
    const config = { get: (key: string) => ({ AWS_S3_BUCKET: 'my.docs', AWS_REGION: 'sa-east-1' })[key] };
    service = new UsersService(userModel as any, {} as any, config as any);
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
