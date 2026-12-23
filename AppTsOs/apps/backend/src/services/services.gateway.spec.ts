import { UserRole } from '@trasteos/shared';
import { ServicesGateway } from './services.gateway';

describe('ServicesGateway', () => {
  const ownerId = '64b000000000000000000001';
  const driverId = '64b000000000000000000002';
  const strangerId = '64b000000000000000000003';
  const serviceId = '64b0000000000000000000aa';

  let jwtService: { verify: jest.Mock };
  let serviceModel: { findById: jest.Mock };
  let gateway: ServicesGateway;

  const mockServiceLookup = (service: Record<string, unknown> | null) => {
    serviceModel.findById.mockReturnValue({
      select: () => ({ lean: () => ({ exec: () => Promise.resolve(service) }) }),
    });
  };

  const makeClient = (user?: { userId: string; email: string; role: UserRole }) => ({
    id: 'socket-1',
    data: { user },
    join: jest.fn(),
    handshake: { auth: {}, headers: {} },
  });

  beforeEach(() => {
    jwtService = { verify: jest.fn() };
    serviceModel = { findById: jest.fn() };
    gateway = new ServicesGateway(jwtService as any, serviceModel as any, { exists: async () => null } as any);
  });

  describe('handshake authentication', () => {
    const runMiddleware = (socket: any) => {
      let middleware: (socket: any, next: (err?: Error) => void) => void = () => undefined;
      gateway.afterInit({ use: (fn: any) => { middleware = fn; } } as any);
      const next = jest.fn();
      middleware(socket, next);
      return next;
    };

    it('rejects a connection without a token', () => {
      const next = runMiddleware({ handshake: { auth: {}, headers: {} }, data: {} });

      expect(next).toHaveBeenCalledWith(expect.any(Error));
      expect(jwtService.verify).not.toHaveBeenCalled();
    });

    it('rejects a connection with an invalid token', () => {
      jwtService.verify.mockImplementation(() => {
        throw new Error('invalid signature');
      });

      const next = runMiddleware({ handshake: { auth: { token: 'bad' }, headers: {} }, data: {} });

      expect(next).toHaveBeenCalledWith(expect.any(Error));
    });

    it('accepts a valid token from handshake auth and stores the user', () => {
      jwtService.verify.mockReturnValue({ sub: ownerId, email: 'a@b.co', role: UserRole.USER });
      const socket = { handshake: { auth: { token: 'good' }, headers: {} }, data: {} as any };

      const next = runMiddleware(socket);

      expect(jwtService.verify).toHaveBeenCalledWith('good');
      expect(next).toHaveBeenCalledWith();
      expect(socket.data.user).toEqual({ userId: ownerId, email: 'a@b.co', role: UserRole.USER });
    });

    it('accepts a valid bearer token from the Authorization header', () => {
      jwtService.verify.mockReturnValue({ sub: driverId, email: 'd@b.co', role: UserRole.DRIVER });
      const socket = { handshake: { auth: {}, headers: { authorization: 'Bearer good' } }, data: {} as any };

      const next = runMiddleware(socket);

      expect(jwtService.verify).toHaveBeenCalledWith('good');
      expect(next).toHaveBeenCalledWith();
    });
  });

  describe('joinDriver', () => {
    it('lets a driver join only their own room', () => {
      const client = makeClient({ userId: driverId, email: 'd@b.co', role: UserRole.DRIVER });

      const result = gateway.handleJoinDriver(driverId, client as any);

      expect(result).toEqual({ ok: true });
      expect(client.join).toHaveBeenCalledWith(`driver:${driverId}`);
    });

    it('refuses to join another driver room', () => {
      const client = makeClient({ userId: strangerId, email: 'x@b.co', role: UserRole.DRIVER });

      const result = gateway.handleJoinDriver(driverId, client as any);

      expect(result).toEqual({ ok: false, error: 'Forbidden' });
      expect(client.join).not.toHaveBeenCalled();
    });

    it('refuses a non-driver user', () => {
      const client = makeClient({ userId: driverId, email: 'u@b.co', role: UserRole.USER });

      const result = gateway.handleJoinDriver(driverId, client as any);

      expect(result).toEqual({ ok: false, error: 'Forbidden' });
      expect(client.join).not.toHaveBeenCalled();
    });
  });

  describe('joinService', () => {
    it('lets the service owner join', async () => {
      mockServiceLookup({ userId: ownerId, driverId: null });
      const client = makeClient({ userId: ownerId, email: 'a@b.co', role: UserRole.USER });

      const result = await gateway.handleJoinService(serviceId, client as any);

      expect(result).toEqual({ ok: true });
      expect(client.join).toHaveBeenCalledWith(serviceId);
    });

    it('lets the assigned driver join', async () => {
      mockServiceLookup({ userId: ownerId, driverId });
      const client = makeClient({ userId: driverId, email: 'd@b.co', role: UserRole.DRIVER });

      const result = await gateway.handleJoinService(serviceId, client as any);

      expect(result).toEqual({ ok: true });
      expect(client.join).toHaveBeenCalledWith(serviceId);
    });

    it('refuses a user who neither owns nor drives the service', async () => {
      mockServiceLookup({ userId: ownerId, driverId });
      const client = makeClient({ userId: strangerId, email: 'x@b.co', role: UserRole.USER });

      const result = await gateway.handleJoinService(serviceId, client as any);

      expect(result).toEqual({ ok: false, error: 'Forbidden' });
      expect(client.join).not.toHaveBeenCalled();
    });

    it('refuses an invalid service id without querying', async () => {
      const client = makeClient({ userId: ownerId, email: 'a@b.co', role: UserRole.USER });

      const result = await gateway.handleJoinService('not-an-id', client as any);

      expect(result).toEqual({ ok: false, error: 'Forbidden' });
      expect(serviceModel.findById).not.toHaveBeenCalled();
      expect(client.join).not.toHaveBeenCalled();
    });
  });
});
