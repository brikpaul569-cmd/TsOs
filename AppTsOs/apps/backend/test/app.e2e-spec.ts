import { INestApplication, ValidationPipe } from '@nestjs/common';
import { getConnectionToken } from '@nestjs/mongoose';
import { Test } from '@nestjs/testing';
import { MongoMemoryServer } from 'mongodb-memory-server';
import { Connection } from 'mongoose';
import { AddressInfo } from 'net';
import { io, Socket } from 'socket.io-client';

/** Full client/driver loop over real HTTP, sockets and MongoDB (geo queries included). */
describe('Trasteos API (e2e)', () => {
  const ORIGIN = { type: 'Point', coordinates: [-74.0817, 4.6097] };
  const DESTINATION = { type: 'Point', coordinates: [-74.0721, 4.6158] };
  const PASSWORD = 'Password123!';

  let mongo: MongoMemoryServer;
  let app: INestApplication;
  let db: Connection;
  let baseUrl: string;
  const sockets: Socket[] = [];

  type Session = { token: string; id: string };
  let client: Session;
  let otherClient: Session;
  let admin: Session;
  let driverA: Session;
  let driverB: Session;

  const call = async (method: string, path: string, session?: Session, body?: unknown) => {
    const res = await fetch(`${baseUrl}${path}`, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(session ? { Authorization: `Bearer ${session.token}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  };

  const register = async (kind: 'user' | 'driver', email: string): Promise<Session> => {
    const base = { name: `Test ${email}`, email, password: PASSWORD, phone: '+573001112233' };
    const res = kind === 'user'
      ? await call('POST', '/auth/register', undefined, base)
      : await call('POST', '/auth/register-driver', undefined, {
        ...base,
        vehicle: { plate: 'ABC123', brand: 'Chevrolet', model: 'NHR' },
        vehicleType: 'FURGON',
      });
    expect(res.status).toBe(201);
    return { token: res.body.accessToken, id: res.body.userId };
  };

  const serviceBody = (extra: Record<string, unknown> = {}) => ({
    origin: ORIGIN,
    destination: DESTINATION,
    originAddress: 'Calle 1',
    destinationAddress: 'Calle 2',
    vehicleType: 'MEDIUM',
    helpersCount: 1,
    inventory: {
      rooms: 2, largeItems: [], boxesEstimated: 5,
      hasFragileItems: false, hasStairsOrigin: false, hasStairsDestination: false,
    },
    ...extra,
  });

  const goOnline = async (driver: Session) => {
    expect((await call('PATCH', '/drivers/me/availability', driver, { available: true })).status).toBe(200);
    expect((await call('POST', '/services/driver/location', driver, { origin: ORIGIN })).status).toBe(201);
  };

  const connect = async (session: Session) => {
    const socket = io(baseUrl, { transports: ['websocket'], auth: { token: session.token }, forceNew: true });
    sockets.push(socket);
    await new Promise<void>((resolve, reject) => {
      socket.once('connect', () => resolve());
      socket.once('connect_error', reject);
    });
    return socket;
  };

  /** Creates a trip, starts the search and waits until both drivers hold the offer. */
  const offerTrip = async () => {
    const created = await call('POST', '/services', client, serviceBody());
    const id: string = created.body._id;
    expect((await call('POST', `/services/${id}/start-driver-search`, client)).status).toBe(201);
    for (let i = 0; i < 100; i += 1) {
      const { body } = await call('GET', `/services/${id}`, client);
      if (body.assignment.offeredDriverIds.length === 2) return id;
      await new Promise((r) => setTimeout(r, 50));
    }
    throw new Error('drivers never received the offer');
  };

  const respond = (id: string, driver: Session, accept = true) =>
    call('POST', `/services/${id}/driver-response`, driver, { accept });

  const setStatus = (id: string, session: Session, status: string) =>
    call('PATCH', `/services/${id}/status`, session, { status });

  beforeAll(async () => {
    mongo = await MongoMemoryServer.create();
    // Set before the module loads: process.env wins over the developer's .env file.
    process.env.MONGODB_URI = mongo.getUri('trasteos-e2e');
    process.env.JWT_SECRET = 'e2e-secret';
    process.env.GOOGLE_MAPS_API_KEY = '';
    process.env.AWS_S3_BUCKET = '';

    const { AppModule } = await import('../src/app.module');
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
    await app.listen(0, '127.0.0.1');
    baseUrl = `http://127.0.0.1:${(app.getHttpServer().address() as AddressInfo).port}`;

    db = app.get<Connection>(getConnectionToken());
    await db.asPromise();
    if (db.host !== '127.0.0.1') throw new Error('Refusing to run e2e tests against a non-local database');
    await Promise.all(Object.values(db.models).map((m) => m.init()));

    client = await register('user', 'client@test.co');
    otherClient = await register('user', 'other@test.co');
    driverA = await register('driver', 'driver-a@test.co');
    driverB = await register('driver', 'driver-b@test.co');
    await register('user', 'admin@test.co');
    await db.collection('users').updateOne({ email: 'admin@test.co' }, { $set: { role: 'ADMIN' } });
    const login = await call('POST', '/auth/login', undefined, { email: 'admin@test.co', password: PASSWORD });
    admin = { token: login.body.accessToken, id: login.body.userId };
  });

  afterAll(async () => {
    sockets.forEach((s) => s.disconnect());
    await app?.close();
    await mongo?.stop();
  });

  it('reports health', async () => {
    expect(await call('GET', '/health')).toEqual({ status: 200, body: { status: 'ok', database: 'connected' } });
  });

  describe('input validation', () => {
    it.each([
      ['missing origin', { origin: undefined }],
      ['missing inventory', { inventory: undefined }],
      ['one coordinate', { origin: { type: 'Point', coordinates: [-74] } }],
      ['swapped, out of range coordinates', { origin: { type: 'Point', coordinates: [4.6, -174] } }],
    ])('rejects a service with %s', async (_name, extra) => {
      expect((await call('POST', '/services', client, serviceBody(extra))).status).toBe(400);
    });

    it('accepts a directions request', async () => {
      const res = await call('POST', '/maps/directions', client, {
        originLat: 4.6, originLng: -74.08, destLat: 4.61, destLng: -74.07,
      });
      expect(res.status).toBe(201);
    });

    it('answers 409 to simultaneous sign-ups with the same email', async () => {
      const body = { name: 'Dup', email: 'dup@test.co', password: PASSWORD, phone: '+573001112233' };
      const results = await Promise.all([1, 2].map(() => call('POST', '/auth/register', undefined, body)));
      expect(results.map((r) => r.status).sort()).toEqual([201, 409]);
    });
  });

  describe('pricing', () => {
    const quoteBody = { origin: ORIGIN, destination: DESTINATION, vehicleType: 'MEDIUM', helpersCount: 1 };

    it('requires a session to quote', async () => {
      expect((await call('POST', '/services/quote', undefined, quoteBody)).status).toBe(401);
      expect((await call('POST', '/services/quote', client, quoteBody)).status).toBe(201);
    });

    it('ignores the price sent by the client', async () => {
      const quote = await call('POST', '/services/quote', client, quoteBody);
      const created = await call('POST', '/services', client, serviceBody({ totalPrice: 1 }));
      expect(created.status).toBe(201);
      expect(created.body.totalPrice).toBe(quote.body.estimatedPrice);
    });
  });

  describe('access and large items', () => {
    const inventory = (extra: Record<string, unknown>) => ({ inventory: { ...serviceBody().inventory, ...extra } });

    it('charges a created trip for its stairs, as quoted', async () => {
      const floors = { floorOrigin: 3, elevatorOrigin: false, floorDestination: 6, elevatorDestination: true };
      const quote = await call('POST', '/services/quote', client, {
        origin: ORIGIN, destination: DESTINATION, vehicleType: 'MEDIUM', helpersCount: 1, ...floors,
      });
      expect(quote.body.stairsSurcharge).toBe(35000);
      const created = await call('POST', '/services', client, serviceBody({
        ...inventory({ ...floors, hasStairsOrigin: true, largeItems: [{ type: 'Nevera', quantity: 1 }] }),
        notes: '  Portería por la calle 12  ',
      }));
      expect(created.status).toBe(201);
      expect(created.body.totalPrice).toBe(quote.body.estimatedPrice);
      expect(created.body.notes).toBe('Portería por la calle 12');
    });

    it.each([
      ['an impossible floor', inventory({ floorOrigin: 500 })],
      ['too many of one item', inventory({ largeItems: [{ type: 'Cama', quantity: 1000 }] })],
      ['an endless list', inventory({ largeItems: Array.from({ length: 31 }, () => ({ type: 'Cama', quantity: 1 })) })],
      ['a very long item name', inventory({ largeItems: [{ type: 'x'.repeat(61), quantity: 1 }] })],
      ['very long notes', { notes: 'x'.repeat(301) }],
    ])('rejects %s', async (_name, extra) => {
      expect((await call('POST', '/services', client, serviceBody(extra))).status).toBe(400);
    });
  });

  describe('driver approval', () => {
    it('lists drivers by approval, only for admins', async () => {
      const ids = async (list: string) => (await call('GET', `/drivers/${list}`, admin)).body.map((d: any) => d._id);
      expect((await call('GET', '/drivers/approved', driverA)).status).toBe(403);
      const driver = await register('driver', 'listed@test.co');
      expect(await ids('pending')).toContain(driver.id);
      expect(await ids('approved')).not.toContain(driver.id);
      await call('PATCH', `/drivers/${driver.id}/approval`, admin, { approved: true });
      expect(await ids('pending')).not.toContain(driver.id);
      const { body } = await call('GET', '/drivers/approved', admin);
      const listed = body.find((d: any) => d._id === driver.id);
      expect(listed.email).toBe('listed@test.co');
      expect(listed.passwordHash).toBeUndefined();
      // The next tests count on who is pending.
      await db.collection('users').deleteOne({ email: 'listed@test.co' });
    });

    it('keeps an unapproved driver offline', async () => {
      expect((await call('PATCH', '/drivers/me/availability', driverA, { available: true })).status).toBe(403);
    });

    it('is restricted to admins', async () => {
      const path = `/drivers/${driverA.id}/approval`;
      expect((await call('PATCH', path, driverA, { approved: true })).status).toBe(403);
      expect((await call('PATCH', path, client, { approved: true })).status).toBe(403);
      expect((await call('GET', '/drivers/pending', client)).status).toBe(403);
    });

    it('lets an admin list and approve drivers', async () => {
      const pending = await call('GET', '/drivers/pending', admin);
      expect(pending.body.map((d: any) => d._id).sort()).toEqual([driverA.id, driverB.id].sort());
      expect(pending.body[0].passwordHash).toBeUndefined();
      for (const d of [driverA, driverB]) {
        const res = await call('PATCH', `/drivers/${d.id}/approval`, admin, { approved: true });
        expect(res.body).toMatchObject({ isApproved: true, isActiveDriver: true });
      }
      expect((await call('GET', '/drivers/pending', admin)).body).toEqual([]);
    });

    it('does not approve an account that is not a driver', async () => {
      expect((await call('PATCH', `/drivers/${client.id}/approval`, admin, { approved: true })).status).toBe(404);
    });

    it('does not let a driver edit their own rating or availability through the profile', async () => {
      expect((await call('PUT', '/drivers/me', driverA, { rating: 5 })).status).toBe(400);
      expect((await call('PUT', '/drivers/me', driverA, { available: true })).status).toBe(400);
      expect((await call('PUT', '/drivers/me', driverA, { vehicleBrand: 'Kia' })).status).toBe(200);
    });

    it('stores uploaded document metadata and rejects other file types', async () => {
      const upload = (type: string) => {
        const form = new FormData();
        form.append('files', new Blob(['x'], { type }), 'licencia.pdf');
        return fetch(`${baseUrl}/drivers/me/documents`, {
          method: 'POST', headers: { Authorization: `Bearer ${driverA.token}` }, body: form,
        });
      };
      const cwd = process.cwd();
      const dir = await import('fs').then((fs) => fs.mkdtempSync(`${require('os').tmpdir()}/trasteos-`));
      process.chdir(dir);
      try {
        const ok = await upload('application/pdf');
        expect(ok.status).toBe(201);
        expect((await ok.json()).documents).toEqual([
          expect.objectContaining({ filename: 'licencia.pdf', type: 'application/pdf', verified: false }),
        ]);
        expect((await upload('text/html')).status).toBe(400);
      } finally {
        process.chdir(cwd);
      }
    });

    describe('required documents', () => {
      const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
      const PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1]);
      const cwd = process.cwd();
      let dir: string;
      let sender: Session;

      const send = (who: Session, kind: string, content: Buffer | null) => {
        const form = new FormData();
        if (content) form.append('file', new Blob([new Uint8Array(content)], { type: 'image/jpeg' }), 'foto.jpg');
        return fetch(`${baseUrl}/drivers/me/documents/${kind}`, {
          method: 'PUT', headers: { Authorization: `Bearer ${who.token}` }, body: form,
        });
      };
      const view = (who: Session, kind: string, id = sender.id) =>
        fetch(`${baseUrl}/drivers/${id}/documents/${kind}`, { headers: { Authorization: `Bearer ${who.token}` } });

      beforeAll(async () => {
        dir = require('fs').mkdtempSync(`${require('os').tmpdir()}/trasteos-`);
        process.chdir(dir);
        sender = await register('driver', 'papers@test.co');
      });
      afterAll(async () => {
        process.chdir(cwd);
        await db.collection('users').deleteOne({ email: 'papers@test.co' });
      });

      it('lets a driver send each one, and only an admin see it', async () => {
        const sent = await send(sender, 'SOAT', JPEG);
        expect(sent.status).toBe(200);
        expect(await sent.json()).toEqual([{ kind: 'SOAT', uploadedAt: expect.any(String) }]);

        const seen = await view(admin, 'SOAT');
        expect(seen.status).toBe(200);
        expect(seen.headers.get('content-type')).toBe('image/jpeg');
        expect(seen.headers.get('cache-control')).toBe('no-store');
        expect(Buffer.from(await seen.arrayBuffer())).toEqual(JPEG);
        for (const other of [sender, driverB, client]) expect((await view(other, 'SOAT')).status).toBe(403);
        expect((await fetch(`${baseUrl}/drivers/${sender.id}/documents/SOAT`)).status).toBe(401);
        expect((await send(client, 'SOAT', JPEG)).status).toBe(403);
      });

      it('replaces the one already sent, without keeping the old file', async () => {
        await send(sender, 'LICENSE', JPEG);
        const list = await (await send(sender, 'SOAT', PNG)).json();
        expect(list.map((d: any) => d.kind).sort()).toEqual(['LICENSE', 'SOAT']);
        const seen = await view(admin, 'SOAT');
        expect(seen.headers.get('content-type')).toBe('image/png');
        expect(Buffer.from(await seen.arrayBuffer())).toEqual(PNG);
        expect(require('fs').readdirSync(`${dir}/uploads`)).toHaveLength(2);
      });

      it('keeps them all when several arrive at once', async () => {
        await Promise.all(['LICENSE', 'OWNERSHIP_CARD', 'SOAT', 'SOAT'].map((kind) => send(sender, kind, JPEG)));
        const { documents } = await db.collection('users').findOne({ email: 'papers@test.co' }) as any;
        expect(documents.map((d: any) => d.kind).sort()).toEqual(['LICENSE', 'OWNERSHIP_CARD', 'SOAT']);
      });

      it('tells the admin when the driver was approved, to notice photos changed later', async () => {
        const before = Date.now();
        await call('PATCH', `/drivers/${sender.id}/approval`, admin, { approved: true });
        const listed = (await call('GET', '/drivers/approved', admin)).body.find((d: any) => d._id === sender.id);
        expect(new Date(listed.approvedAt).getTime()).toBeGreaterThanOrEqual(before);
        await call('PATCH', `/drivers/${sender.id}/approval`, admin, { approved: false });
      });

      it('rejects what is not a photo, whatever it claims to be', async () => {
        expect((await send(sender, 'SOAT', Buffer.from('<script>'))).status).toBe(400);
        expect((await send(sender, 'SOAT', null)).status).toBe(400);
        expect((await send(sender, 'PASSPORT', JPEG)).status).toBe(400);
      });

      it('answers 404 for what was never sent or is gone', async () => {
        expect((await view(admin, 'SOAT', driverB.id)).status).toBe(404);
        expect((await view(admin, 'SOAT', 'nope')).status).toBe(404);
        require('fs').rmSync(`${dir}/uploads`, { recursive: true });
        expect((await view(admin, 'SOAT')).status).toBe(404);
      });
    });
  });

  describe('assignment and trip', () => {
    beforeAll(async () => {
      await goOnline(driverA);
      await goOnline(driverB);
    });

    // The same two drivers leave trips in several tests, which would add up to the daily limit.
    beforeEach(() => db.collection('services').updateMany(
      { 'bookingReturns.0': { $exists: true } },
      { $pull: { bookingReturns: { reason: { $ne: null } } } } as any,
    ));

    it('runs a trip from request to completion', async () => {
      const driverSocket = await connect(driverA);
      await driverSocket.emitWithAck('joinDriver', driverA.id);
      const offer = new Promise<any>((resolve) => driverSocket.once('driver:offerReceived', resolve));

      const id = await offerTrip();
      expect(await offer).toMatchObject({ serviceId: id, vehicleType: 'MEDIUM' });

      const clientSocket = await connect(client);
      expect(await clientSocket.emitWithAck('joinService', id)).toEqual({ ok: true });
      const intruder = await connect(otherClient);
      expect(await intruder.emitWithAck('joinService', id)).toMatchObject({ ok: false });
      const assigned = new Promise<any>((resolve) => clientSocket.once('driverAssigned', resolve));
      const location = new Promise<any>((resolve) => clientSocket.once('driverLocation', resolve));

      expect((await respond(id, driverA)).status).toBe(201);
      expect((await assigned).driver).toMatchObject({ driverId: driverA.id, phone: '+573001112233' });

      const details = await call('GET', `/services/${id}`, client);
      expect(details.body).toMatchObject({ status: 'DRIVER_ACCEPTED', driver: { driverId: driverA.id } });
      expect((await call('GET', `/services/${id}`, otherClient)).status).toBe(403);
      expect((await call('GET', `/services/${id}`, driverB)).status).toBe(403);

      expect((await setStatus(id, driverA, 'COMPLETED')).status).toBe(400);
      expect((await setStatus(id, driverB, 'DRIVER_ARRIVED')).status).toBe(403);
      expect((await call('PATCH', '/drivers/me/availability', driverA, { available: true })).status).toBe(409);

      expect((await setStatus(id, driverA, 'DRIVER_ARRIVED')).status).toBe(200);
      expect((await setStatus(id, driverA, 'LOADING')).status).toBe(200);
      await call('POST', '/services/driver/location', driverA, { origin: ORIGIN });
      expect((await location).coordinates).toEqual(ORIGIN.coordinates);
      for (const status of ['IN_TRANSIT', 'UNLOADING', 'COMPLETED']) {
        expect((await setStatus(id, driverA, status)).status).toBe(200);
      }

      expect((await call('GET', '/drivers/me', driverA)).body.available).toBe(true);
    });

    it('tells drivers about stairs and large items before they accept, but not the notes', async () => {
      const socket = await connect(driverA);
      await socket.emitWithAck('joinDriver', driverA.id);
      const offer = new Promise<any>((resolve) => socket.once('driver:offerReceived', resolve));
      const { body } = await call('POST', '/services', client, serviceBody({
        inventory: {
          ...serviceBody().inventory, hasStairsOrigin: true, floorOrigin: 4,
          largeItems: [{ type: 'Cama', quantity: 2 }],
        },
        notes: 'Llamar al llegar',
      }));
      await call('POST', `/services/${body._id}/start-driver-search`, client);
      const received = await offer;
      expect(received.inventorySummary).toMatchObject({
        floorOrigin: 4, elevatorOrigin: false, largeItems: [{ type: 'Cama', quantity: 2 }], largeItemsCount: 1,
      });
      expect(JSON.stringify(received)).not.toContain('Llamar al llegar');
      await setStatus(body._id, admin, 'CANCELLED');
    });

    it('gives the trip to exactly one of two simultaneous drivers', async () => {
      const id = await offerTrip();
      const results = await Promise.all([respond(id, driverA), respond(id, driverB)]);
      expect(results.map((r) => r.status).sort()).toEqual([201, 400]);

      const winner = results[0].status === 201 ? driverA : driverB;
      const loser = winner === driverA ? driverB : driverA;
      expect((await call('GET', '/drivers/me', winner)).body.available).toBe(false);
      expect((await call('GET', '/drivers/me', loser)).body.available).toBe(true);

      expect((await setStatus(id, winner, 'CANCELLED')).status).toBe(200);
      expect((await call('GET', '/drivers/me', winner)).body.available).toBe(true);
    });

    it('does not let one driver accept two trips at once', async () => {
      const ids = [await offerTrip(), await offerTrip()];
      const results = await Promise.all(ids.map((id) => respond(id, driverA)));
      expect(results.map((r) => r.status).sort()).toEqual([201, 400]);

      const won = ids[results.findIndex((r) => r.status === 201)];
      const lost = ids.find((id) => id !== won)!;
      expect((await setStatus(won, driverA, 'CANCELLED')).status).toBe(200);
      expect((await setStatus(lost, admin, 'CANCELLED')).status).toBe(200);
    });

    it('starts a single search when the request is repeated', async () => {
      const { body } = await call('POST', '/services', client, serviceBody());
      const start = () => call('POST', `/services/${body._id}/start-driver-search`, client);
      const results = await Promise.all([start(), start(), start()]);
      expect(results.map((r) => r.status)).toEqual([201, 201, 201]);
      const starts = new Set(results.map((r) => r.body.assignment.startedAt));
      expect(starts.size).toBe(1);
      await setStatus(body._id, admin, 'CANCELLED');
    });

    it('only lets drivers who were offered the trip answer', async () => {
      const { body } = await call('POST', '/services', client, serviceBody({ origin: { type: 'Point', coordinates: [-75.56, 6.24] } }));
      await call('POST', `/services/${body._id}/start-driver-search`, client);
      const res = await respond(body._id, driverA);
      // 403 while searching; 400 if the search already ended without candidates.
      expect([400, 403]).toContain(res.status);
      expect((await call('GET', `/services/${body._id}`, client)).body.driverId).toBeUndefined();
    });

    it('lets an admin assign a driver who then confirms', async () => {
      const id = await offerTrip();
      expect((await call('POST', `/services/${id}/assign-driver`, admin, { driverId: 'nope' })).status).toBe(404);
      expect((await call('POST', `/services/${id}/assign-driver`, admin, { driverId: driverB.id })).status).toBe(201);
      expect((await setStatus(id, driverB, 'DRIVER_ACCEPTED')).status).toBe(200);
      expect((await setStatus(id, driverB, 'CANCELLED')).status).toBe(200);
    });

    it('records acceptance only when an assigned driver confirms', async () => {
      const id = await offerTrip();
      await call('POST', `/services/${id}/assign-driver`, admin, { driverId: driverA.id });
      expect((await call('GET', `/services/${id}`, client)).body.acceptedAt).toBeUndefined();
      await setStatus(id, driverA, 'DRIVER_ACCEPTED');
      expect((await call('GET', `/services/${id}`, client)).body.acceptedAt).toBeDefined();
      await setStatus(id, admin, 'CANCELLED');
    });

    it('keeps a driver offline if they stopped working during the trip', async () => {
      const id = await offerTrip();
      expect((await respond(id, driverA)).status).toBe(201);
      await call('PATCH', '/drivers/me/availability', driverA, { available: false });
      await setStatus(id, admin, 'CANCELLED');
      expect((await call('GET', '/drivers/me', driverA)).body.available).toBe(false);
      await goOnline(driverA);
    });

    it('does not let a driver go online while an acceptance is in progress', async () => {
      const users = app.get<Connection>(getConnectionToken()).models.User;
      await users.updateOne({ _id: driverA.id }, { $set: { available: false, reservedAt: new Date() } });
      expect((await call('PATCH', '/drivers/me/availability', driverA, { available: true })).status).toBe(409);

      // An abandoned reservation must not lock the driver out.
      await users.updateOne({ _id: driverA.id }, { $set: { reservedAt: new Date(Date.now() - 60_000) } });
      expect((await call('PATCH', '/drivers/me/availability', driverA, { available: true })).status).toBe(200);
    });

    it('frees the driver when claiming the trip fails', async () => {
      const id = await offerTrip();
      const services = app.get<Connection>(getConnectionToken()).models.Service;
      const failure = jest.spyOn(services, 'findOneAndUpdate').mockImplementationOnce(() => {
        throw new Error('database down');
      });
      expect((await respond(id, driverA)).status).toBe(500);
      failure.mockRestore();
      expect((await call('GET', '/drivers/me', driverA)).body.available).toBe(true);
      expect((await respond(id, driverA)).status).toBe(201);
      await setStatus(id, admin, 'CANCELLED');
    });

    it('keeps the driver on the trip when only the reply of the claim is lost', async () => {
      const id = await offerTrip();
      const services = app.get<Connection>(getConnectionToken()).models.Service;
      const original = services.findOneAndUpdate.bind(services) as any;
      const failure = jest.spyOn(services, 'findOneAndUpdate').mockImplementationOnce(((...args: any[]) => ({
        exec: async () => {
          await original(...args).exec();
          throw new Error('connection lost');
        },
      })) as any);
      expect((await respond(id, driverA)).status).toBe(500);
      failure.mockRestore();
      expect((await call('GET', '/drivers/me', driverA)).body.available).toBe(false);
      await setStatus(id, admin, 'CANCELLED');
      expect((await call('GET', '/drivers/me', driverA)).body.available).toBe(true);
    });

    it('restarts a search that was left without a running process', async () => {
      const id = await offerTrip();
      const services = app.get<Connection>(getConnectionToken()).models.Service;
      // Same state a restart leaves behind: searching, but unknown to this process.
      const orphan = (await services.findById(id).lean()) as any;
      delete orphan._id;
      const { _id } = await services.create({ ...orphan, assignment: { ...orphan.assignment, offeredDriverIds: [] } });
      expect((await call('POST', `/services/${_id}/start-driver-search`, client)).status).toBe(201);
      await new Promise((resolve) => setTimeout(resolve, 300));
      const restarted = (await services.findById(_id).lean()) as any;
      expect(restarted.assignment.offeredDriverIds).toContain(driverA.id);
    });

    describe('cancellation by the client', () => {
      const cancel = (id: string, session: Session) => call('POST', `/services/${id}/cancel`, session);
      const isAvailable = async (driver: Session) => (await call('GET', '/drivers/me', driver)).body.available;

      it('frees the assigned driver and tells them at once', async () => {
        const id = await offerTrip();
        expect((await respond(id, driverA)).status).toBe(201);
        // Only in their own room: they may not have the trip open.
        const socket = await connect(driverA);
        await socket.emitWithAck('joinDriver', driverA.id);
        const notice = new Promise<any>((resolve) => socket.once('serviceUpdated', resolve));

        const res = await cancel(id, client);
        expect(res.status).toBe(200);
        expect(res.body).toMatchObject({ status: 'CANCELLED', cancelledBy: 'USER' });
        expect(res.body.cancelledAt).toBeDefined();
        expect(await notice).toMatchObject({ serviceId: id, status: 'CANCELLED', event: 'cancelledByClient' });
        expect(await isAvailable(driverA)).toBe(true);
        expect((await setStatus(id, driverA, 'DRIVER_ARRIVED')).status).toBe(400);
      });

      it('withdraws the offers of a search', async () => {
        const socket = await connect(driverA);
        await socket.emitWithAck('joinDriver', driverA.id);
        const id = await offerTrip();
        const withdrawn = new Promise<any>((resolve) => socket.once('driver:offerTaken', resolve));
        expect((await cancel(id, client)).status).toBe(200);
        expect(await withdrawn).toMatchObject({ serviceId: id, status: 'CANCELLED' });
        expect((await respond(id, driverA)).status).toBe(400);
        expect(await isAvailable(driverA)).toBe(true);
      });

      it('does not offer a trip cancelled while drivers were being looked up', async () => {
        const locations = app.get<Connection>(getConnectionToken()).models.DriverLocation;
        const { body } = await call('POST', '/services', client, serviceBody());
        const original = locations.aggregate.bind(locations) as any;
        let lookedUp!: () => void;
        const lookup = new Promise<void>((resolve) => { lookedUp = resolve; });
        const spy = jest.spyOn(locations, 'aggregate').mockImplementationOnce(((...args: any[]) => ({
          exec: async () => {
            const drivers = await original(...args).exec();
            expect((await cancel(body._id, client)).status).toBe(200);
            lookedUp();
            return drivers;
          },
        })) as any);
        const offered: string[] = [];
        const socket = await connect(driverA);
        await socket.emitWithAck('joinDriver', driverA.id);
        socket.on('driver:offerReceived', (offer) => offered.push(offer.serviceId));
        await call('POST', `/services/${body._id}/start-driver-search`, client);
        await lookup;
        await new Promise((resolve) => setTimeout(resolve, 200));
        spy.mockRestore();
        expect(offered).toEqual([]);
      });

      it('never leaves a driver taken when it coincides with an acceptance', async () => {
        for (let i = 0; i < 5; i += 1) {
          const id = await offerTrip();
          const [, cancelled] = await Promise.all([respond(id, driverA), cancel(id, client)]);
          expect(cancelled.status).toBe(200);
          expect((await call('GET', `/services/${id}`, client)).body.status).toBe('CANCELLED');
          expect(await isAvailable(driverA)).toBe(true);
        }
      });

      it('frees the driver on a repeat if it failed the first time, but not from a newer trip', async () => {
        const users = app.get<Connection>(getConnectionToken()).models.User;
        const id = await offerTrip();
        await respond(id, driverA);
        const failure = jest.spyOn(users, 'findOneAndUpdate').mockImplementationOnce(() => {
          throw new Error('database down');
        });
        expect((await cancel(id, client)).status).toBe(200);
        failure.mockRestore();
        expect(await isAvailable(driverA)).toBe(false);
        expect((await cancel(id, client)).status).toBe(200);
        expect(await isAvailable(driverA)).toBe(true);

        const next = await offerTrip();
        expect((await respond(next, driverA)).status).toBe(201);
        expect((await cancel(id, client)).status).toBe(200);
        expect(await isAvailable(driverA)).toBe(false);
        await cancel(next, client);
      });

      it('is only for the owner, can be repeated and ends when loading starts', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        expect((await cancel(id, otherClient)).status).toBe(403);
        expect((await cancel(id, driverA)).status).toBe(403);
        await setStatus(id, driverA, 'DRIVER_ARRIVED');
        await setStatus(id, driverA, 'LOADING');
        expect((await cancel(id, client)).status).toBe(409);
        expect(await isAvailable(driverA)).toBe(false);
        const byDriver = await setStatus(id, driverA, 'CANCELLED');
        expect(byDriver.body).toMatchObject({ status: 'CANCELLED', cancelledBy: 'DRIVER' });

        // Repeating it is harmless and keeps who cancelled first.
        const again = await cancel(id, client);
        expect(again.status).toBe(200);
        expect(again.body.cancelledBy).toBe('DRIVER');
        expect((await cancel('nope', client)).status).toBe(404);
      });
    });

    describe('a search that found nobody', () => {
      const FAR = { type: 'Point', coordinates: [-60, -10] };
      const retry = (id: string, session: Session, body: object = {}) => call('POST', `/services/${id}/retry`, session, body);
      const details = async (id: string) => (await call('GET', `/services/${id}`, client)).body;
      const until = async (id: string, status: string) => {
        for (let i = 0; i < 60; i += 1) {
          if ((await details(id)).status === status) return;
          await new Promise((r) => setTimeout(r, 50));
        }
        throw new Error(`never ${status}`);
      };
      const notFound = async () => {
        const { body } = await call('POST', '/services', client, serviceBody({ origin: FAR, destination: FAR }));
        await call('POST', `/services/${body._id}/start-driver-search`, client);
        await until(body._id, 'NO_DRIVERS_AVAILABLE');
        return body._id as string;
      };

      it('starts again at the same price, once', async () => {
        const id = await notFound();
        expect((await retry(id, otherClient)).status).toBe(403);
        const { totalPrice } = await details(id);
        await db.models.Service.updateOne({ _id: id }, { $set: { origin: ORIGIN, scheduledAt: new Date() } });
        const both = await Promise.all([retry(id, client), retry(id, client)]);
        expect(both.map((r) => r.status)).toEqual([200, 200]);
        await new Promise((r) => setTimeout(r, 300));
        const again = await details(id);
        expect(again).toMatchObject({ status: 'SEARCHING_DRIVER', totalPrice });
        expect(again.scheduledAt).toBeUndefined();
        expect(again.assignment.offeredDriverIds).toHaveLength(2);
        expect((await respond(id, driverA)).status).toBe(201);
        expect((await retry(id, client)).status).toBe(409);
        await call('POST', `/services/${id}/cancel`, client);
        expect((await retry(id, client)).status).toBe(409);
      });

      it('can wait for another date instead', async () => {
        const id = await notFound();
        const scheduledAt = new Date(Date.now() + 24 * 36e5).toISOString();
        expect((await retry(id, client, { scheduledAt: new Date(Date.now() + 6e4).toISOString() })).status).toBe(400);
        expect((await retry(id, client, { scheduledAt })).status).toBe(200);
        expect(await details(id)).toMatchObject({ status: 'SCHEDULED', scheduledAt });
        await call('POST', `/services/${id}/cancel`, client);
      });

      it('is asked for again, with today\'s price, after a day', async () => {
        const id = await notFound();
        await db.models.Service.updateOne(
          { _id: id }, { $set: { updatedAt: new Date(Date.now() - 25 * 36e5) } }, { timestamps: false });
        expect((await retry(id, client)).status).toBe(409);
      });
    });

    it('tells drivers how far the pickup and the delivery are', async () => {
      const socket = await connect(driverA);
      await socket.emitWithAck('joinDriver', driverA.id);
      const offer = new Promise<any>((resolve) => socket.once('driver:offerReceived', resolve));
      const id = await offerTrip();
      expect(await offer).toMatchObject({
        pickupDistanceMeters: expect.any(Number), distanceInKm: expect.any(Number), estimatedMinutes: expect.any(Number),
      });
      expect((await offer).distanceInKm).toBeGreaterThan(0);
      await call('POST', `/services/${id}/cancel`, client);
    });

    it('records when a trip was completed', async () => {
      const id = await offerTrip();
      await respond(id, driverA);
      for (const status of ['DRIVER_ARRIVED', 'LOADING', 'IN_TRANSIT', 'UNLOADING', 'COMPLETED']) {
        await setStatus(id, driverA, status);
      }
      const { body } = await call('GET', `/services/${id}`, client);
      expect(Date.now() - Date.parse(body.completedAt)).toBeLessThan(5000);
    });

    describe('cancellation by the driver', () => {
      const giveUp = (id: string, driver: Session, reason: string) =>
        call('POST', `/services/${id}/driver-cancel`, driver, { reason });
      const isAvailable = async (driver: Session) => (await call('GET', '/drivers/me', driver)).body.available;
      const cancel = (id: string) => call('POST', `/services/${id}/cancel`, client);

      it('looks for another driver at once, with a single search', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        const seesClient = await connect(client);
        await seesClient.emitWithAck('joinService', id);
        const events: any[] = [];
        seesClient.on('serviceUpdated', (e: any) => events.push(e));
        const offered = await connect(driverB);
        await offered.emitWithAck('joinDriver', driverB.id);
        const offers: any[] = [];
        offered.on('driver:offerReceived', (e: any) => offers.push(e));
        const former = await connect(driverA);
        await former.emitWithAck('joinService', id);
        const heard: any[] = [];
        former.on('driverAccepted', (e: any) => heard.push(e));

        expect((await giveUp(id, driverA, 'TOO_FAR')).status).toBe(200);
        await new Promise((r) => setTimeout(r, 400));
        const { body } = await call('GET', `/services/${id}`, client);
        expect(body).toMatchObject({ status: 'SEARCHING_DRIVER', driver: null });
        expect(body.assignment.offeredDriverIds).toEqual([driverB.id]);
        expect(offers.map((o) => o.serviceId)).toEqual([id]);
        expect(events[0]).toMatchObject({ status: 'SEARCHING_DRIVER', event: 'driverCancelled' });
        expect(await isAvailable(driverA)).toBe(true);
        expect((await call('GET', `/services/${id}`, driverA)).status).toBe(403);

        expect((await respond(id, driverB)).status).toBe(201);
        await new Promise((r) => setTimeout(r, 100));
        expect(heard).toEqual([]);
        expect((await call('GET', `/services/${id}`, client)).body.driver.driverId).toBe(driverB.id);
        await cancel(id);
      });

      it('leaves a search that was replaced without effect on the new one', async () => {
        const { ServicesService } = await import('../src/services/services.service');
        const service = app.get(ServicesService) as any;
        const { batchTimeoutMs } = service;
        service.batchTimeoutMs = 2000;
        try {
          const socket = await connect(driverB);
          await socket.emitWithAck('joinDriver', driverB.id);
          const events: string[] = [];
          socket.on('driver:offerReceived', () => events.push('received'));
          socket.on('driver:offerTaken', () => events.push('taken'));
          const id = await offerTrip();
          await respond(id, driverA);
          await new Promise((r) => setTimeout(r, 1000));
          await giveUp(id, driverA, 'TOO_FAR');
          await new Promise((r) => setTimeout(r, 300));
          const before = (await call('GET', `/services/${id}`, client)).body.assignment;
          // Meanwhile the first search wakes up; the second one is still waiting for its answer.
          await new Promise((r) => setTimeout(r, 1000));
          const after = (await call('GET', `/services/${id}`, client)).body;
          expect(before.offeredDriverIds).toEqual([driverB.id]);
          expect(after.assignment).toEqual(before);
          // The first offer is withdrawn before the new one, which stays.
          expect(events).toEqual(['received', 'taken', 'received']);
          await cancel(id);
        } finally {
          service.batchTimeoutMs = batchTimeoutMs;
        }
      });

      it('accepts a repeated request and keeps the search of the first one', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        const both = await Promise.all([giveUp(id, driverA, 'TOO_FAR'), giveUp(id, driverA, 'TOO_FAR')]);
        expect(both.map((r) => r.status)).toEqual([200, 200]);
        expect((await giveUp(id, driverA, 'TOO_FAR')).status).toBe(200);
        const startedAt = async () => (await call('GET', `/services/${id}`, client)).body.assignment.startedAt;
        const before = await startedAt();
        // Joins the search under way instead of starting it over.
        await call('POST', `/services/${id}/start-driver-search`, client);
        expect(await startedAt()).toBe(before);

        // Given the trip again by an admin, leaving it is a new cancellation.
        const again = await call('POST', `/services/${id}/assign-driver`, admin, { driverId: driverA.id });
        expect(again.status).toBeLessThan(300);
        expect((await giveUp(id, driverA, 'TOO_FAR')).status).toBe(200);
        expect((await call('GET', `/services/${id}`, client)).body).toMatchObject({ status: 'SEARCHING_DRIVER', driver: null });
        await cancel(id);
      });

      it('takes the driver offline when they cannot work', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        expect((await giveUp(id, driverA, 'VEHICLE_PROBLEM')).status).toBe(200);
        expect(await isAvailable(driverA)).toBe(false);
        await cancel(id);
        await goOnline(driverA);
      });

      it('ends the trip when the client does not show up, only after arriving', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        expect((await giveUp(id, driverA, 'CLIENT_NO_SHOW')).status).toBe(409);
        await setStatus(id, driverA, 'DRIVER_ARRIVED');
        expect((await giveUp(id, driverA, 'CLIENT_NO_SHOW')).status).toBe(200);
        expect((await call('GET', `/services/${id}`, client)).body).toMatchObject({
          status: 'CANCELLED', cancelledBy: 'DRIVER', cancelReason: 'CLIENT_NO_SHOW',
        });
        expect((await giveUp(id, driverA, 'CLIENT_NO_SHOW')).status).toBe(200);
        expect((await giveUp(id, driverB, 'CLIENT_NO_SHOW')).status).toBe(403);
        expect(await isAvailable(driverA)).toBe(true);
      });

      it('is only for the assigned driver, with a known reason and before loading', async () => {
        const id = await offerTrip();
        await respond(id, driverA);
        expect((await giveUp(id, driverB, 'OTHER')).status).toBe(403);
        expect((await giveUp(id, client, 'OTHER')).status).toBe(403);
        expect((await giveUp(id, driverA, 'BECAUSE')).status).toBe(400);
        await setStatus(id, driverA, 'DRIVER_ARRIVED');
        await setStatus(id, driverA, 'LOADING');
        expect((await giveUp(id, driverA, 'OTHER')).status).toBe(409);
        await setStatus(id, admin, 'CANCELLED');
      });
    });

    describe('payment and rating', () => {
      // Later tests expect users nobody has rated.
      afterAll(async () => {
        await db.collection('ratings').deleteMany({});
        await db.collection('users').updateMany({}, { $set: { rating: 0 } });
      });

      const finish = async (body: Record<string, unknown> = {}) => {
        const created = await call('POST', '/services', client, serviceBody(body));
        const id: string = created.body._id;
        await call('POST', `/services/${id}/start-driver-search`, client);
        for (let i = 0; i < 100 && (await respond(id, driverA)).status !== 201; i += 1) {
          await new Promise((r) => setTimeout(r, 50));
        }
        for (const s of ['DRIVER_ARRIVED', 'LOADING', 'IN_TRANSIT', 'UNLOADING', 'COMPLETED']) {
          expect((await setStatus(id, driverA, s)).status).toBe(200);
        }
        return id;
      };
      const paid = (id: string, driver: Session) => call('POST', `/services/${id}/payment-received`, driver);
      const rate = (id: string, who: Session, body: unknown) => call('POST', `/services/${id}/rating`, who, body);

      it('tells the driver how the client pays before they accept', async () => {
        expect((await call('POST', '/services', client, serviceBody({ paymentMethod: 'CARD' }))).status).toBe(400);
        const socket = await connect(driverA);
        await socket.emitWithAck('joinDriver', driverA.id);
        const offer = new Promise<any>((resolve) => socket.once('driver:offerReceived', resolve));
        const created = await call('POST', '/services', client, serviceBody({ paymentMethod: 'NEQUI' }));
        await call('POST', `/services/${created.body._id}/start-driver-search`, client);
        expect(await offer).toMatchObject({ paymentMethod: 'NEQUI' });
        await call('POST', `/services/${created.body._id}/cancel`, client);
        // Older apps do not send it.
        expect((await call('POST', '/services', client, serviceBody())).body.paymentMethod).toBe('CASH');
      });

      it('records the payment once, by its driver and after the trip', async () => {
        const active = await offerTrip();
        await respond(active, driverA);
        expect((await paid(active, driverA)).status).toBe(409);
        await call('POST', `/services/${active}/cancel`, client);

        const id = await finish();
        expect((await paid(id, driverB)).status).toBe(403);
        expect((await paid(id, client)).status).toBe(403);
        const socket = await connect(client);
        await socket.emitWithAck('joinService', id);
        const told = new Promise<any>((resolve) => socket.once('serviceUpdated', resolve));
        expect((await paid(id, driverA)).status).toBe(200);
        expect(await told).toMatchObject({ status: 'COMPLETED', event: 'paymentReceived' });
        const { paidAt } = (await call('GET', `/services/${id}`, client)).body;
        expect(paidAt).toBeTruthy();
        expect((await paid(id, driverA)).status).toBe(200);
        expect((await call('GET', `/services/${id}`, client)).body.paidAt).toBe(paidAt);
      });

      it('lets each side rate the other once and shows the average', async () => {
        const first = await finish();
        const second = await finish();
        expect((await rate(first, client, { stars: 5, tags: ['PUNCTUAL'], comment: 'Muy bien' })).status).toBe(200);
        // A repeat, for example after losing the reply, changes nothing.
        expect((await rate(first, client, { stars: 1 })).body).toMatchObject({ stars: 5 });
        // Nor do several at once.
        const together = await Promise.all(Array.from({ length: 8 }, () => rate(second, client, { stars: 4 })));
        expect(together.map((r) => r.status)).toEqual(Array(8).fill(200));
        expect((await rate(first, driverA, { stars: 3 })).status).toBe(200);

        const seen = (await call('GET', `/services/${first}`, client)).body;
        expect(seen).toMatchObject({ myRating: 5, driver: { rating: 4.5 } });
        // Neither side learns what the other said.
        expect(JSON.stringify((await call('GET', `/services/${first}`, driverA)).body)).not.toContain('Muy bien');
        expect((await call('GET', `/services/${first}`, driverA)).body.myRating).toBe(3);

        // Their own profile shows it too, without signing in again.
        const profile = (await call('GET', '/auth/me', client)).body;
        expect(profile).toMatchObject({ id: client.id, userId: client.id, email: 'client@test.co', role: 'USER', rating: 3 });
        expect(JSON.stringify(profile)).not.toContain('passwordHash');
        expect((await call('GET', '/auth/me')).status).toBe(401);

        const next = await offerTrip();
        await respond(next, driverA);
        expect((await call('GET', `/services/${next}`, driverA)).body.client.rating).toBe(3);
        await call('POST', `/services/${next}/cancel`, client);
      });

      it('only accepts ratings of finished trips from their two sides', async () => {
        const id = await finish();
        expect((await rate(id, otherClient, { stars: 5 })).status).toBe(403);
        expect((await rate(id, driverB, { stars: 5 })).status).toBe(403);
        for (const body of [{}, { stars: 0 }, { stars: 6 }, { stars: 4.5 }, { stars: 5, tags: ['X'] }, { stars: 5, comment: 'a'.repeat(301) }]) {
          expect((await rate(id, client, body)).status).toBe(400);
        }
        const active = await offerTrip();
        await respond(active, driverA);
        expect((await rate(active, client, { stars: 5 })).status).toBe(409);
        await call('POST', `/services/${active}/cancel`, client);
      });
    });

    it('shows the client contact to the driver only while the trip is active', async () => {
      const id = await offerTrip();
      await respond(id, driverA);
      const contact = async (session: Session) => (await call('GET', `/services/${id}`, session)).body.client;
      expect(await contact(driverA)).toEqual({ name: 'Test client@test.co', phone: '+573001112233' });
      expect(await contact(client)).toBeUndefined();
      await setStatus(id, admin, 'CANCELLED');
      expect(await contact(driverA)).toBeUndefined();
    });

    describe('scheduled moves', () => {
      const HOUR = 3_600_000;
      const inHours = (hours: number) => new Date(Date.now() + hours * HOUR).toISOString();
      const models = () => app.get<Connection>(getConnectionToken()).models;
      const schedule = async (hours: number, extra: Record<string, unknown> = {}): Promise<string> => {
        const res = await call('POST', '/services', client, serviceBody({
          scheduledAt: inHours(hours), originAddress: 'Calle 45 # 13-20, Chapinero, Bogotá', notes: 'Timbre dañado', ...extra,
        }));
        expect(res.status).toBe(201);
        expect(res.body.status).toBe('SCHEDULED');
        return res.body._id;
      };
      const moveTo = (id: string, hours: number) =>
        models().Service.updateOne({ _id: id }, { $set: { scheduledAt: new Date(Date.now() + hours * HOUR) } });
      const book = (id: string, driver: Session) => call('POST', `/services/${id}/book`, driver);
      const giveBack = (id: string, driver: Session) => call('DELETE', `/services/${id}/book`, driver);
      const cancel = (id: string) => call('POST', `/services/${id}/cancel`, client);
      const statusOf = async (id: string) => (await call('GET', `/services/${id}`, client)).body.status;
      const isAvailable = async (driver: Session) => (await call('GET', '/drivers/me', driver)).body.available;
      const launch = async () => {
        const { ServicesService } = await import('../src/services/services.service');
        await app.get(ServicesService).launchDueSearches();
      };

      // The daily limit of returned bookings must not carry over between tests.
      afterEach(async () => {
        await models().Service.updateMany({}, { $unset: { bookingReturns: 1 } });
      });

      it.each([['too soon', 1], ['in the past', -5], ['too far ahead', 24 * 61]])('rejects a date %s', async (_name, hours) => {
        const res = await call('POST', '/services', client, serviceBody({ scheduledAt: inHours(hours as number) }));
        expect(res.status).toBe(400);
      });

      it('rejects a date that cannot be read', async () => {
        const res = await call('POST', '/services', client, serviceBody({ scheduledAt: '2027-W02-5' }));
        expect(res.status).toBe(400);
      });

      it('goes back to the list when the driver leaves well before the date', async () => {
        const id = await schedule(2.5);
        expect((await book(id, driverA)).status).toBe(200);
        expect((await setStatus(id, driverA, 'DRIVER_ACCEPTED')).status).toBe(200);
        const socket = await connect(client);
        await socket.emitWithAck('joinService', id);
        const told = new Promise<any>((resolve) => socket.once('serviceUpdated', resolve));
        expect((await call('POST', `/services/${id}/driver-cancel`, driverA, { reason: 'OTHER' })).status).toBe(200);
        expect(await told).toMatchObject({ status: 'SCHEDULED', event: 'driverCancelled' });
        expect((await call('GET', `/services/${id}`, client)).body).toMatchObject({ status: 'SCHEDULED', driver: null });
        expect(await isAvailable(driverA)).toBe(true);
        const sees = async (driver: Session) =>
          (await call('GET', '/services/open', driver)).body.some((s: any) => s.serviceId === id);
        expect(await sees(driverB)).toBe(true);
        expect(await sees(driverA)).toBe(false);
        expect((await book(id, driverA)).status).toBe(409);
        expect((await book(id, driverB)).status).toBe(200);
        await cancel(id);
      });

      it('prices the hour of the move, not the hour of the request', async () => {
        // Next Tuesday at 07:00 in Bogota: peak hour.
        const peak = new Date(Date.now() + 24 * HOUR);
        while (peak.getUTCDay() !== 2) peak.setUTCDate(peak.getUTCDate() + 1);
        peak.setUTCHours(12, 0, 0, 0);
        const quote = await call('POST', '/services/quote', client, {
          origin: ORIGIN, destination: DESTINATION, vehicleType: 'MEDIUM', helpersCount: 1, scheduledAt: peak.toISOString(),
        });
        expect(quote.body.peakHourSurcharge).toBe(10000);
        const id = await schedule(48, { scheduledAt: peak.toISOString() });
        expect((await call('GET', `/services/${id}`, client)).body.totalPrice).toBe(quote.body.estimatedPrice);
        await cancel(id);
      });

      it('lists open moves to suitable drivers without revealing the client', async () => {
        const id = await schedule(48);
        const large = await schedule(48, { vehicleType: 'LARGE' });
        const open = await call('GET', '/services/open', driverA);
        const mine = open.body.find((s: any) => s.serviceId === id);
        expect(mine).toMatchObject({ originArea: 'Calle 45, Chapinero, Bogotá', vehicleType: 'MEDIUM', helpersCount: 1 });
        const text = JSON.stringify(open.body);
        for (const secret of ['13-20', 'Timbre', client.id, 'client@test.co']) expect(text).not.toContain(secret);
        // A van cannot take a large move.
        expect(open.body.some((s: any) => s.serviceId === large)).toBe(false);
        expect((await book(large, driverA)).status).toBe(403);
        expect((await call('GET', '/services/open', client)).status).toBe(403);
        await cancel(id);
        await cancel(large);
      });

      it.each([
        ['Calle 45 # 13-20, Chapinero, Bogotá', 'Calle 45, Chapinero, Bogotá'],
        ['Calle 45 13-20, Chapinero', 'Calle 45, Chapinero'],
        ['Carrera 7 Número 45-10, Bogotá D.C., Colombia', 'Carrera 7, Bogotá D.C.'],
        ['Cl. 45A Sur #13-20 Apto 301, Kennedy, Bogotá', 'Cl. 45A Sur, Kennedy, Bogotá'],
        ['Av. Carrera 30 No. 45-03, Bogota', 'Av. Carrera 30, Bogota'],
        ['Kr 7 bis n° 45, Usaquén', 'Kr 7 bis, Usaquén'],
        ['cra 7 45 10', 'cra 7'],
        ['Edificio Torre Real, Casa de Ana, Chía', 'Chía'],
        ['Avenida Boyacá 12-34', 'Bogotá y alrededores'],
        ['Conjunto Los Pinos torre 2', 'Bogotá y alrededores'],
      ])('shows only the area of "%s"', async (originAddress, area) => {
        const id = await schedule(48, { originAddress });
        const open = await call('GET', '/services/open', driverA);
        expect(open.body.find((s: any) => s.serviceId === id).originArea).toBe(area);
        await cancel(id);
      });

      it('is booked by exactly one driver, who stays on the market', async () => {
        const id = await schedule(48);
        const socket = await connect(client);
        await socket.emitWithAck('joinService', id);
        const assigned = new Promise<any>((resolve) => socket.once('driverAssigned', resolve));
        const results = await Promise.all([book(id, driverA), book(id, driverB)]);
        expect(results.map((r) => r.status).sort()).toEqual([200, 409]);
        const winner = results[0].status === 200 ? driverA : driverB;
        const loser = winner === driverA ? driverB : driverA;
        expect((await assigned).driver).toMatchObject({ driverId: winner.id, phone: '+573001112233' });
        expect(await isAvailable(winner)).toBe(true);

        const seen = await call('GET', `/services/${id}`, winner);
        expect(seen.body).toMatchObject({ status: 'BOOKED', notes: 'Timbre dañado', client: { phone: '+573001112233' } });
        expect((await call('GET', `/services/${id}`, loser)).status).toBe(403);
        expect((await call('GET', '/services/open', loser)).body.some((s: any) => s.serviceId === id)).toBe(false);

        // Neither starting days ahead nor cancelling for the client.
        expect((await setStatus(id, winner, 'DRIVER_ACCEPTED')).status).toBe(409);
        expect((await setStatus(id, winner, 'CANCELLED')).status).toBe(403);
        await cancel(id);
      });

      it('does not let one driver book moves that overlap', async () => {
        const ids = [await schedule(48), await schedule(50), await schedule(60)];
        const results = await Promise.all(ids.slice(0, 2).map((id) => book(id, driverA)));
        expect(results.filter((r) => r.status === 200).length).toBeLessThanOrEqual(1);
        const booked = await models().Service.countDocuments({ _id: { $in: ids.slice(0, 2) }, status: 'BOOKED' });
        expect(booked).toBeLessThanOrEqual(1);
        expect((await book(ids[2], driverA)).status).toBe(200);
        for (const id of ids) await cancel(id);
      });

      it('goes back to the list when the driver gives it back', async () => {
        const id = await schedule(48);
        await book(id, driverA);
        expect((await giveBack(id, driverB)).status).toBe(409);
        const socket = await connect(driverA);
        expect(await socket.emitWithAck('joinService', id)).toEqual({ ok: true });
        expect((await giveBack(id, driverA)).status).toBe(200);
        expect(await statusOf(id)).toBe('SCHEDULED');
        expect((await call('GET', `/services/${id}`, driverA)).status).toBe(403);
        // They no longer hear about it either.
        const heard: string[] = [];
        socket.on('driverAssigned', (e: any) => heard.push(e.serviceId));
        expect((await book(id, driverB)).status).toBe(200);
        await new Promise((resolve) => setTimeout(resolve, 100));
        expect(heard).toEqual([]);
        await cancel(id);
      });

      it('cannot be used to collect client details by booking and returning', async () => {
        const ids: string[] = [];
        for (let i = 0; i < 4; i++) ids.push(await schedule(48 + i * 10));
        for (const id of ids.slice(0, 3)) {
          expect((await book(id, driverA)).status).toBe(200);
          expect((await giveBack(id, driverA)).status).toBe(200);
          // Not the same one twice.
          expect((await book(id, driverA)).status).toBe(409);
        }
        const open = (await call('GET', '/services/open', driverA)).body.map((s: any) => s.serviceId);
        expect(open).not.toContain(ids[0]);
        expect(open).toContain(ids[3]);
        // Nor many in a day.
        expect((await book(ids[3], driverA)).status).toBe(409);
        expect((await book(ids[3], driverB)).status).toBe(200);
        expect((await call('GET', `/services/${ids[0]}`, client)).body.bookingReturns).toBeUndefined();
        for (const id of ids) await cancel(id);
      });

      it('answers the same when a booking is sent twice', async () => {
        const id = await schedule(48);
        expect((await book(id, driverA)).status).toBe(200);
        const again = await book(id, driverA);
        expect(again.status).toBe(200);
        expect(again.body).toMatchObject({ status: 'BOOKED', driverId: driverA.id });
        await cancel(id);
      });

      it('looks for someone else when the driver does not set off', async () => {
        const late = await schedule(48);
        const onTime = await schedule(60);
        await book(late, driverA);
        await book(onTime, driverB);
        await moveTo(late, -0.25);
        await moveTo(onTime, -0.1);
        await launch();
        await new Promise((resolve) => setTimeout(resolve, 300));
        expect(await statusOf(onTime)).toBe('BOOKED');
        const { body } = await call('GET', `/services/${late}`, client);
        expect(body.status).not.toBe('BOOKED');
        expect(body.driverId).toBeUndefined();
        // Not offered to the one who did not show up.
        expect(body.assignment?.offeredDriverIds ?? []).not.toContain(driverA.id);
        await cancel(late);
        await cancel(onTime);
      });

      it('becomes a normal trip when the driver starts it', async () => {
        const id = await schedule(48);
        await book(id, driverA);
        await moveTo(id, 2);
        await call('PATCH', '/drivers/me/availability', driverA, { available: false });
        expect((await setStatus(id, driverA, 'DRIVER_ACCEPTED')).status).toBe(409);
        await goOnline(driverA);
        expect((await setStatus(id, driverA, 'DRIVER_ACCEPTED')).status).toBe(200);
        expect(await isAvailable(driverA)).toBe(false);
        // The trip under way still counts when booking another one close to it.
        const close = await schedule(3);
        expect((await book(close, driverA)).status).toBe(409);
        await cancel(close);
        for (const s of ['DRIVER_ARRIVED', 'LOADING', 'IN_TRANSIT', 'UNLOADING', 'COMPLETED']) {
          expect((await setStatus(id, driverA, s)).status).toBe(200);
        }
        expect(await isAvailable(driverA)).toBe(true);
      });

      it('cancelling a booking does not free a driver who is on another trip', async () => {
        const booked = await schedule(48);
        await book(booked, driverA);
        const current = await offerTrip();
        expect((await respond(current, driverA)).status).toBe(201);
        expect((await cancel(booked)).status).toBe(200);
        expect((await cancel(booked)).status).toBe(200);
        expect(await isAvailable(driverA)).toBe(false);
        await setStatus(current, admin, 'CANCELLED');
        expect(await isAvailable(driverA)).toBe(true);
      });

      it('does not offer immediate trips to a driver with a booking coming up', async () => {
        const id = await schedule(48);
        await book(id, driverA);
        await moveTo(id, 1);
        const { body } = await call('POST', '/services', client, serviceBody());
        await call('POST', `/services/${body._id}/start-driver-search`, client);
        await new Promise((resolve) => setTimeout(resolve, 300));
        const { offeredDriverIds } = (await call('GET', `/services/${body._id}`, client)).body.assignment;
        expect(offeredDriverIds).toEqual([driverB.id]);
        await cancel(body._id);
        await cancel(id);
      });

      it('searches for a driver shortly before when nobody booked, and tries again if none is found', async () => {
        const far = await schedule(48);
        const near = await schedule(48);
        const nowhere = await schedule(48, { origin: { type: 'Point', coordinates: [-75.56, 6.24] } });
        await moveTo(near, 0.5);
        await moveTo(nowhere, 0.5);
        await launch();
        await new Promise((resolve) => setTimeout(resolve, 500));
        expect(await statusOf(far)).toBe('SCHEDULED');
        expect(await statusOf(near)).toBe('SEARCHING_DRIVER');
        // Not given up on: it waits for the next round.
        const waiting = (await models().Service.findById(nowhere).lean()) as any;
        expect(waiting.status).toBe('SCHEDULED');
        expect(waiting.nextSearchAt.getTime()).toBeGreaterThan(Date.now());
        expect((await respond(near, driverA)).status).toBe(201);
        expect(await isAvailable(driverA)).toBe(false);

        // Past its time there is no point in searching any more.
        await models().Service.updateOne({ _id: nowhere }, { $set: { scheduledAt: new Date(Date.now() - HOUR) } });
        await launch();
        expect(await statusOf(nowhere)).toBe('NO_DRIVERS_AVAILABLE');
        await cancel(near);
        await cancel(far);
      });

      it('gives back the bookings of a driver who loses approval', async () => {
        const id = await schedule(48);
        await book(id, driverB);
        await call('PATCH', `/drivers/${driverB.id}/approval`, admin, { approved: false });
        expect(await statusOf(id)).toBe('SCHEDULED');
        expect((await book(id, driverB)).status).toBe(403);
        expect((await call('GET', '/services/open', driverB)).status).toBe(403);
        await cancel(id);
        await call('PATCH', `/drivers/${driverB.id}/approval`, admin, { approved: true });
        await goOnline(driverB);
      });
    });

    it('takes a driver off the market when approval is revoked', async () => {
      await call('PATCH', `/drivers/${driverB.id}/approval`, admin, { approved: false });
      const found = await call('POST', '/services/search-drivers', client, { origin: ORIGIN });
      expect(found.body.map((d: any) => d.driverId)).toEqual([driverA.id]);
    });
  });

  describe('corrections, reports and limits', () => {
    const PHOTO = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1]);
    const trips = () => db.models.Service;
    const cwd = process.cwd();
    let driver: Session;

    const send = (kind: string) => {
      const form = new FormData();
      form.append('file', new Blob([new Uint8Array(PHOTO)]), 'foto.jpg');
      return fetch(`${baseUrl}/drivers/me/documents/${kind}`, {
        method: 'PUT', headers: { Authorization: `Bearer ${driver.token}` }, body: form,
      }).then((r) => r.json());
    };
    const mine = async () => (await call('GET', '/drivers/me', driver)).body;
    const problems = async () => Object.fromEntries((await mine()).documents.map((d: any) => [d.kind, d.problem]));
    const approve = () => call('PATCH', `/drivers/${driver.id}/approval`, admin, { approved: true });
    const tripWith = async (changes: Record<string, unknown>) => {
      const { body } = await call('POST', '/services', client, serviceBody());
      await trips().updateOne({ _id: body._id }, { $set: { driverId: driver.id, ...changes } });
      return body._id as string;
    };

    beforeAll(async () => {
      process.chdir(require('fs').mkdtempSync(`${require('os').tmpdir()}/trasteos-`));
      driver = await register('driver', 'corrections@test.co');
      await approve();
    });
    afterAll(async () => {
      process.chdir(cwd);
      await trips().deleteMany({ driverId: driver.id });
      await db.collection('users').deleteOne({ email: 'corrections@test.co' });
    });

    describe('photos of the cargo', () => {
      const add = (id: string, who: Session, content: Buffer = PHOTO) => {
        const form = new FormData();
        form.append('file', new Blob([new Uint8Array(content)]), 'foto.jpg');
        return fetch(`${baseUrl}/services/${id}/photos`, {
          method: 'POST', headers: { Authorization: `Bearer ${who.token}` }, body: form,
        });
      };
      const photosOf = async (id: string, who = client) => (await call('GET', `/services/${id}`, who)).body.photos;
      const view = (id: string, photo: string, who: Session) =>
        fetch(`${baseUrl}/services/${id}/photos/${photo}`, { headers: { Authorization: `Bearer ${who.token}` } });

      // A driver on a trip cannot do much else.
      afterEach(() => trips().updateMany({ driverId: driver.id }, { $set: { status: 'COMPLETED' } }));

      it('are taken by both sides before and after, and seen only by them and the admin', async () => {
        const id = await tripWith({ status: 'LOADING' });
        expect((await add(id, driver)).status).toBe(201);
        await trips().updateOne({ _id: id }, { $set: { status: 'IN_TRANSIT' } });
        expect((await add(id, driver)).status).toBe(409);
        await trips().updateOne({ _id: id }, { $set: { status: 'COMPLETED', completedAt: new Date() } });
        expect((await add(id, client)).status).toBe(201);
        const photos = await photosOf(id);
        expect(photos).toEqual([
          { id: expect.any(String), stage: 'BEFORE', byDriver: true, takenAt: expect.any(String) },
          { id: expect.any(String), stage: 'AFTER', byDriver: false, takenAt: expect.any(String) },
        ]);
        for (const who of [client, driver, admin]) {
          const seen = await view(id, photos[0].id, who);
          expect(seen.status).toBe(200);
          expect(seen.headers.get('cache-control')).toBe('no-store');
          expect(Buffer.from(await seen.arrayBuffer())).toEqual(PHOTO);
        }
        expect((await view(id, photos[0].id, otherClient)).status).toBe(403);
        expect((await view(id, 'nope', client)).status).toBe(404);
        expect((await add(id, otherClient)).status).toBe(403);
        expect((await add(id, admin)).status).toBe(403);
        expect((await add(id, driver, Buffer.from('<script>'))).status).toBe(400);

        await trips().updateOne({ _id: id }, { $set: { completedAt: new Date(Date.now() - 25 * 36e5) } });
        expect((await add(id, client)).status).toBe(409);
        // Where they are stored is nobody's business.
        const list = (await call('GET', '/services', client)).body;
        expect(JSON.stringify(list)).toContain(id);
        expect(JSON.stringify(list)).not.toContain('photos');
        for (const seen of [list, (await call('GET', `/services/${id}`, client)).body]) {
          expect(JSON.stringify(seen)).not.toContain('uploads');
          expect(JSON.stringify(seen)).not.toContain('takenBy');
        }
      });

      it('are up to 6 per side and stage, even when sent at once', async () => {
        const id = await tripWith({ status: 'DRIVER_ARRIVED' });
        const sent = await Promise.all(Array.from({ length: 8 }, () => add(id, driver)));
        expect(sent.map((r) => r.status).sort()).toEqual([...Array(6).fill(201), 409, 409]);
        expect((await add(id, client)).status).toBe(201);
        expect(await photosOf(id)).toHaveLength(7);
      });

      it('go away with the account of the client', async () => {
        const owner = await register('user', 'photographed@test.co');
        const { body } = await call('POST', '/services', owner, serviceBody());
        const set = (changes: object) => trips().updateOne({ _id: body._id }, { $set: changes });
        await set({ driverId: driver.id, status: 'LOADING' });
        await add(body._id, driver);
        const [{ id }] = await photosOf(body._id, driver);
        const files = () => require('fs').readdirSync('uploads').filter((name: string) => name.includes(id));
        expect(files()).toHaveLength(1);
        await set({ status: 'COMPLETED', completedAt: new Date() });
        expect((await call('POST', '/account/delete', owner, { password: PASSWORD })).status).toBe(200);
        expect(files()).toHaveLength(0);
        expect(await photosOf(body._id, driver)).toEqual([]);
        expect((await add(body._id, driver)).status).toBe(409);
        expect(await photosOf(body._id, driver)).toEqual([]);
      });

      it('leave neither file nor record when they cannot be stored', async () => {
        const { FileStorage } = await import('../src/storage/file-storage');
        const id = await tripWith({ status: 'LOADING' });
        const storage = app.get(FileStorage);
        const store = storage.store.bind(storage);
        let name = '';
        // Stored, but the answer is lost.
        const upload = jest.spyOn(storage, 'store').mockImplementationOnce(async (...file) => {
          name = file[1];
          await store(...file);
          throw new Error('connection lost');
        });
        try {
          expect((await add(id, driver)).status).toBe(500);
        } finally {
          upload.mockRestore();
        }
        expect(name).not.toBe('');
        expect(require('fs').readdirSync('uploads').filter((file: string) => file.includes(name))).toEqual([]);
        expect(await photosOf(id)).toEqual([]);
      });

      it('leave no file behind when the account is deleted during the upload', async () => {
        const owner = await register('user', 'uploading@test.co');
        const { body } = await call('POST', '/services', owner, serviceBody());
        await trips().updateOne(
          { _id: body._id },
          { $set: { driverId: driver.id, status: 'COMPLETED', completedAt: new Date() } },
        );
        const { FileStorage } = await import('../src/storage/file-storage');
        const { AccountService } = await import('../src/users/account.service');
        const storage = app.get(FileStorage);
        const store = storage.store.bind(storage);
        let name = '';
        const upload = jest.spyOn(storage, 'store').mockImplementationOnce(async (...file) => {
          name = file[1];
          // Not through HTTP: deletions are limited per minute, and other tests need theirs.
          await app.get(AccountService).delete({ userId: owner.id, role: 'USER' } as any, PASSWORD);
          return store(...file);
        });
        try {
          expect((await add(body._id, driver)).status).toBe(409);
        } finally {
          upload.mockRestore();
        }
        expect(name).not.toBe('');
        expect(require('fs').readdirSync('uploads').filter((file: string) => file.includes(name))).toEqual([]);
        expect(await photosOf(body._id, driver)).toEqual([]);
      });
    });

    describe('photo of the driver', () => {
      const photo = (id: string, who: Session) =>
        fetch(`${baseUrl}/services/${id}/driver-photo`, { headers: { Authorization: `Bearer ${who.token}` } });

      it('is shown to the client of the trip unless it was sent back', async () => {
        const id = await tripWith({ status: 'DRIVER_ACCEPTED' });
        const summary = async () => (await call('GET', `/services/${id}`, client)).body.driver;
        expect((await summary()).photoAt).toBeUndefined();
        expect((await photo(id, client)).status).toBe(404);

        const sent = await send('PHOTO');
        const { uploadedAt } = sent.find((d: any) => d.kind === 'PHOTO');
        expect((await summary()).photoAt).toBe(uploadedAt);
        const seen = await photo(id, client);
        expect(seen.status).toBe(200);
        expect(Buffer.from(await seen.arrayBuffer())).toEqual(PHOTO);
        expect((await photo(id, otherClient)).status).toBe(403);
        expect(JSON.stringify(await summary())).not.toContain('uploads');

        await call('PATCH', `/drivers/${driver.id}/documents/PHOTO`, admin, { problem: 'BLURRY', uploadedAt });
        expect((await summary()).photoAt).toBeUndefined();
        expect((await photo(id, client)).status).toBe(404);

        await trips().updateOne({ _id: id }, { $set: { status: 'COMPLETED' } });
        await db.models.User.updateOne({ _id: driver.id }, { $set: { documents: [] } });
      });
    });

    describe('saved places', () => {
      const place = (address: string) => ({ address, latitude: 4.65, longitude: -74.06 });
      const save = (who: Session | undefined, places: unknown) => call('PUT', '/account/places', who, { places });

      it('are kept in the account, and only there', async () => {
        const owner = await register('user', 'places@test.co');
        expect((await call('GET', '/account/places', owner)).body).toEqual([]);
        const places = [place('Calle 45 # 13-20'), place('Carrera 7 # 60-10')];
        expect(await save(owner, places)).toMatchObject({ status: 200, body: places });
        expect((await call('GET', '/account/places', owner)).body).toEqual(places);
        expect((await call('GET', '/account/places', client)).body).toEqual([]);
        expect(JSON.stringify((await call('GET', '/auth/me', owner)).body)).not.toContain('Calle 45');

        expect((await save(undefined, places)).status).toBe(401);
        expect((await save(owner, Array.from({ length: 11 }, () => place('x')))).status).toBe(400);
        expect((await save(owner, [{ ...place('x'), latitude: 100 }])).status).toBe(400);
        expect((await save(owner, [place('x'.repeat(301))])).status).toBe(400);
        expect((await save(owner, 'x')).status).toBe(400);

        await call('POST', '/account/delete', owner, { password: PASSWORD });
        const [left] = (await db.collection('users').find({}).toArray()).filter((u) => String(u._id) === owner.id);
        expect(left.places).toBeUndefined();
      });
    });

    describe('documents sent back', () => {
      const review = (session: Session, body: unknown) =>
        call('PATCH', `/drivers/${driver.id}/documents/SOAT`, session, body);

      it('tells the driver what is wrong until they send another photo', async () => {
        const [{ uploadedAt }] = await send('SOAT');
        expect((await review(client, { problem: 'BLURRY', uploadedAt })).status).toBe(403);
        expect((await review(driver, { problem: 'BLURRY', uploadedAt })).status).toBe(403);
        expect((await review(admin, { problem: 'UGLY', uploadedAt })).status).toBe(400);
        expect((await review(admin, { problem: 'BLURRY', uploadedAt })).status).toBe(200);
        expect(await problems()).toEqual({ SOAT: 'BLURRY' });
        expect((await call('GET', '/auth/me', driver)).body.documentsToResend).toBe(1);

        expect(await send('SOAT')).toEqual([{ kind: 'SOAT', uploadedAt: expect.any(String) }]);
        expect(await problems()).toEqual({ SOAT: undefined });
        expect((await call('GET', '/auth/me', driver)).body.documentsToResend).toBe(0);
        // About a photo that is no longer there.
        expect((await review(admin, { problem: 'BLURRY', uploadedAt })).status).toBe(409);
        expect(await problems()).toEqual({ SOAT: undefined });
      });
    });

    describe('own data', () => {
      it('changes the phone of any user', async () => {
        const res = await call('PATCH', '/account', client, { phone: '+573009998877' });
        expect(res).toMatchObject({ status: 200, body: { phone: '+573009998877' } });
        expect((await call('GET', '/auth/me', client)).body.phone).toBe('+573009998877');
        expect((await call('PATCH', '/account', client, { phone: '123' })).status).toBe(400);
        expect((await call('PATCH', '/account', client, { phone: '+573009998877', role: 'ADMIN' })).status).toBe(400);
        expect((await call('PATCH', '/account', undefined, { phone: '+573009998877' })).status).toBe(401);
        await call('PATCH', '/account', client, { phone: '+573001112233' });
      });

      it('sends a driver with another vehicle back to review, and frees their bookings', async () => {
        const vehicle = { plate: ' xyz987 ', brand: 'Kia', model: 'K2700', vehicleType: 'CAMION', cargoCapacity: 2700 };
        for (const kind of ['LICENSE', 'SOAT', 'OWNERSHIP_CARD']) await send(kind);
        await approve();
        const trip = await tripWith({ status: 'IN_TRANSIT' });
        expect((await call('PUT', '/drivers/me/vehicle', driver, vehicle)).status).toBe(409);
        await trips().updateOne({ _id: trip }, { $set: { status: 'COMPLETED' } });
        const booked = await tripWith({ status: 'BOOKED', scheduledAt: new Date(Date.now() + 9e7) });

        expect((await call('PUT', '/drivers/me/vehicle', client, vehicle)).status).toBe(403);
        expect((await call('PUT', '/drivers/me/vehicle', driver, { ...vehicle, vehicleType: 'BICI' })).status).toBe(400);
        expect((await call('PUT', '/drivers/me/vehicle', driver, vehicle)).status).toBe(200);
        expect(await mine()).toMatchObject({
          vehicle: { plate: 'XYZ987', brand: 'Kia', model: 'K2700' }, vehiclePlate: 'XYZ987', vehicleBrand: 'Kia',
          vehicleType: 'CAMION', cargoCapacity: 2700, isApproved: false, isActiveDriver: false, available: false,
        });
        expect(await problems()).toEqual({ LICENSE: undefined, SOAT: 'OTHER_VEHICLE', OWNERSHIP_CARD: 'OTHER_VEHICLE' });
        expect((await call('GET', `/services/${booked}`, client)).body).toMatchObject({ status: 'SCHEDULED', driver: null });
        await call('POST', `/services/${booked}/cancel`, client);

        // The admin was looking at the previous vehicle.
        const approval = (vehiclePlate: string) =>
          call('PATCH', `/drivers/${driver.id}/approval`, admin, { approved: true, vehiclePlate });
        expect((await approval('ABC123')).status).toBe(409);
        expect((await mine()).isApproved).toBe(false);
        expect((await approval('XYZ987')).status).toBe(200);

        // The only way: otherwise an approved driver could take trips for a vehicle nobody checked.
        expect((await call('PUT', '/drivers/me', driver, { vehicleType: 'FURGON' })).status).toBe(400);
        expect((await call('PUT', '/drivers/me', driver, { vehiclePlate: 'AAA111' })).status).toBe(400);
        await approve();
      });
    });

    describe('reports', () => {
      const report = (id: string, session: Session, body: unknown) => call('POST', `/services/${id}/report`, session, body);
      const open = async () => (await call('GET', '/reports', admin)).body;

      it('reach the admin with who and what, until they are resolved', async () => {
        const id = await tripWith({ status: 'COMPLETED' });
        expect((await call('GET', `/services/${id}`, client)).body.reported).toBe(false);
        expect((await report(id, client, { reason: 'DAMAGED_ITEMS', details: ' Rompió la nevera ' })).status).toBe(200);
        expect((await call('GET', `/services/${id}`, client)).body.reported).toBe(true);
        expect((await call('GET', `/services/${id}`, driver)).body.reported).toBe(false);
        expect((await report(id, driver, { reason: 'NOT_PAID' })).status).toBe(200);

        const list = await open();
        expect(list).toHaveLength(2);
        expect(list[0]).toMatchObject({
          serviceId: id, reason: 'DAMAGED_ITEMS', details: 'Rompió la nevera', reporterRole: 'USER',
          reporter: { name: 'Test client@test.co', phone: '+573001112233' }, other: { name: 'Test corrections@test.co' },
        });
        expect(JSON.stringify(list)).not.toContain('passwordHash');
        for (const session of [client, driver]) {
          expect((await call('GET', '/reports', session)).status).toBe(403);
          expect((await call('PATCH', `/reports/${list[0]._id}`, session, { resolved: true })).status).toBe(403);
        }
        const [{ _id: first, reportedAt }] = list;
        const resolve = (at: string) => call('PATCH', `/reports/${first}`, admin, { resolved: true, reportedAt: at });
        expect((await call('PATCH', `/reports/${first}`, admin, { resolved: true })).status).toBe(400);
        // They wrote again after the admin loaded the list.
        await new Promise((r) => setTimeout(r, 5));
        await report(id, client, { reason: 'DAMAGED_ITEMS', details: 'Y la estufa' });
        expect((await resolve(reportedAt)).status).toBe(409);
        const latest = (await open()).find((r: any) => r._id === first);
        expect(latest.details).toBe('Y la estufa');
        expect((await resolve(latest.reportedAt)).status).toBe(200);
        expect((await resolve(latest.reportedAt)).status).toBe(200);
        expect((await open()).map((r: any) => r.reason)).toEqual(['NOT_PAID']);
        expect((await call('PATCH', '/reports/nope', admin, { resolved: true, reportedAt })).status).toBe(404);

        // Something new about the same trip opens it again instead of adding another.
        expect((await report(id, client, { reason: 'EXTRA_CHARGE' })).status).toBe(200);
        expect((await open()).map((r: any) => r.reason).sort()).toEqual(['EXTRA_CHARGE', 'NOT_PAID']);
      });

      it('are only for who was in the trip, with a known reason', async () => {
        const id = await tripWith({ status: 'COMPLETED' });
        expect((await report(id, otherClient, { reason: 'OTHER' })).status).toBe(403);
        expect((await report(id, driverB, { reason: 'OTHER' })).status).toBe(403);
        expect((await report(id, client, { reason: 'BORED' })).status).toBe(400);
        expect((await report(id, client, { reason: 'OTHER', details: 'x'.repeat(501) })).status).toBe(400);
        const nobody = (await call('POST', '/services', client, serviceBody())).body._id;
        expect((await report(nobody, client, { reason: 'OTHER' })).status).toBe(409);
      });

      it('lose what they say when who wrote them leaves', async () => {
        const user = await register('user', 'reporter@test.co');
        const { body } = await call('POST', '/services', user, serviceBody());
        await trips().updateOne({ _id: body._id }, { $set: { status: 'COMPLETED', driverId: driver.id } });
        await report(body._id, user, { reason: 'OTHER', details: 'Vivo en la 45' });
        expect((await call('POST', '/account/delete', user, { password: PASSWORD })).status).toBe(200);
        const left = (await open()).find((r: any) => r.serviceId === body._id);
        expect(left).toMatchObject({ reason: 'OTHER', reporter: { name: 'Usuario eliminado' } });
        expect(left.details).toBeUndefined();
      });
    });

    describe('drivers who leave many trips', () => {
      const available = async () => (await mine()).available;
      const left = (hoursAgo: number, reason?: string) =>
        ({ bookingReturns: [{ driverId: driver.id, at: new Date(Date.now() - hoursAgo * 36e5), reason }], driverId: null });

      it('stops getting requests for a day after the third, but can keep what was booked', async () => {
        await call('PATCH', '/drivers/me/availability', driver, { available: true });
        // Too long ago, and a booking returned in time: neither counts here.
        await tripWith(left(25, 'TOO_FAR'));
        await tripWith(left(1));
        await tripWith(left(2, 'TOO_FAR'));
        const second = await tripWith({ status: 'DRIVER_ACCEPTED' });
        const reserve = () => db.collection('users').updateOne(
          { email: 'corrections@test.co' }, { $set: { available: false, reservedAt: new Date() } });
        await reserve();
        await call('POST', `/services/${second}/driver-cancel`, driver, { reason: 'TOO_FAR' });
        expect(await available()).toBe(true);

        const third = await tripWith({ status: 'DRIVER_ACCEPTED' });
        await reserve();
        expect((await call('POST', `/services/${third}/driver-cancel`, driver, { reason: 'TOO_FAR' })).status).toBe(200);
        expect(await available()).toBe(false);
        const denied = await call('PATCH', '/drivers/me/availability', driver, { available: true });
        expect(denied.status).toBe(409);
        expect(denied.body.message).toContain('3 viajes');
        expect((await call('PATCH', '/drivers/me/availability', driver, { available: false })).status).toBe(200);
        for (const id of [second, third]) await call('POST', `/services/${id}/cancel`, client);

        const booked = await tripWith({ status: 'BOOKED', scheduledAt: new Date(Date.now() + 36e5) });
        expect((await setStatus(booked, driver, 'DRIVER_ACCEPTED')).status).toBe(200);
        for (const status of ['DRIVER_ARRIVED', 'LOADING', 'IN_TRANSIT', 'UNLOADING', 'COMPLETED']) {
          expect((await setStatus(booked, driver, status)).status).toBe(200);
        }
        expect(await available()).toBe(false);
      });
    });
  });

  describe('account deletion', () => {
    const erase = (session: Session, password: unknown = PASSWORD) => call('POST', '/account/delete', session, { password });
    const users = () => db.collection('users');
    const userDoc = async (id: string) => (await users().find({}).toArray()).find((u) => String(u._id) === id)!;
    const trips = () => db.models.Service;
    const approvedDriver = async (email: string) => {
      const driver = await register('driver', email);
      await call('PATCH', `/drivers/${driver.id}/approval`, admin, { approved: true });
      return driver;
    };
    const tripOf = async (owner: Session, changes: Record<string, unknown>, extra: Record<string, unknown> = {}) => {
      const { body } = await call('POST', '/services', owner, serviceBody({
        originAddress: 'Calle 45 # 13-20 Apto 301, Chapinero, Bogotá', destinationAddress: 'Carrera 7 # 120-30, Usaquén',
        notes: 'Timbre dañado', ...extra,
      }));
      await trips().updateOne({ _id: body._id }, { $set: changes });
      return body._id as string;
    };

    it('needs a session and the password, and is not for admins', async () => {
      const user = await register('user', 'keeps@test.co');
      expect((await call('POST', '/account/delete', undefined, { password: PASSWORD })).status).toBe(401);
      expect((await erase(user, null)).status).toBe(400);
      expect((await erase(user, { $ne: '' })).status).toBe(400);
      // Not 401: the app would take it as an expired session.
      expect((await erase(user, 'Otra-clave-1')).status).toBe(403);
      expect((await erase(admin)).status).toBe(403);
      expect((await call('GET', '/auth/me', user)).body.email).toBe('keeps@test.co');
    });

    it('erases a client, ends what was pending and keeps the history of the other side', async () => {
      const user = await register('user', 'leaves@test.co');
      const driver = await approvedDriver('stays@test.co');
      const done = await tripOf(user, { status: 'COMPLETED', driverId: driver.id });
      const booked = await tripOf(user, { status: 'BOOKED', driverId: driver.id, scheduledAt: new Date(Date.now() + 9e7) });
      const created = await tripOf(user, {});
      await call('POST', `/services/${done}/rating`, user, { stars: 4, comment: 'Soy Ana' });
      await call('POST', `/services/${done}/rating`, driver, { stars: 5, comment: 'Vive en el 301' });
      const own = await connect(user);
      const dropped = new Promise((resolve) => own.once('disconnect', resolve));
      const theirs = await connect(driver);
      await theirs.emitWithAck('joinDriver', driver.id);
      const told = new Promise<any>((resolve) => theirs.once('serviceUpdated', resolve));

      expect((await erase(user)).status).toBe(200);

      expect(await told).toMatchObject({ serviceId: booked, event: 'cancelledByClient' });
      await dropped;
      expect((await call('GET', '/auth/me', user)).status).toBe(401);
      expect((await call('POST', '/services', user, serviceBody())).status).toBe(401);
      expect((await call('POST', '/auth/login', undefined, { email: 'leaves@test.co', password: PASSWORD })).status).toBe(401);
      const again = await connect(user);
      await new Promise((resolve) => (again.connected ? again.once('disconnect', resolve) : resolve(null)));

      const left = JSON.stringify([
        await userDoc(user.id),
        await trips().find({ userId: user.id }).lean(),
        await db.collection('ratings').find({ serviceId: done }).toArray(),
      ]);
      for (const secret of ['leaves@test.co', '3001112233', '13-20', 'Apto 301', 'en el 301', '120-30', 'Timbre', 'Soy Ana', '-74.0817']) {
        expect(left).not.toContain(secret);
      }
      for (const id of [booked, created]) expect((await trips().findById(id))!.status).toBe('CANCELLED');
      const kept = (await call('GET', '/services', driver)).body.find((s: any) => s._id === done);
      expect(kept).toMatchObject({
        status: 'COMPLETED', originAddress: 'Calle 45, Chapinero, Bogotá', destinationAddress: 'Carrera 7, Usaquén',
      });
      expect((await call('GET', '/auth/me', driver)).body.rating).toBe(4);
      // The email is free again.
      await register('user', 'leaves@test.co');
    });

    it('waits for the trip in progress to end, for both sides', async () => {
      const user = await register('user', 'busy@test.co');
      const driver = await approvedDriver('busy-driver@test.co');
      const id = await tripOf(user, { status: 'IN_TRANSIT', driverId: driver.id });
      expect((await erase(user)).status).toBe(409);
      expect((await erase(driver)).status).toBe(409);
      expect((await call('GET', '/auth/me', driver)).body).toMatchObject({ email: 'busy-driver@test.co', isApproved: true });
      await trips().updateOne({ _id: id }, { $set: { status: 'COMPLETED' } });
      // Taking another trip at this very moment.
      await users().updateOne({ email: 'busy-driver@test.co' }, { $set: { reservedAt: new Date() } });
      expect((await erase(driver)).status).toBe(409);
      await users().updateOne({ email: 'busy-driver@test.co' }, { $unset: { reservedAt: 1 } });
      expect((await erase(driver)).status).toBe(200);
      expect((await erase(user)).status).toBe(200);
    });

    it('erases a driver with their documents and position, and returns their bookings', async () => {
      const fs = await import('fs');
      const cwd = process.cwd();
      const dir = fs.mkdtempSync(`${require('os').tmpdir()}/trasteos-`);
      process.chdir(dir);
      try {
        const driver = await approvedDriver('gone-driver@test.co');
        const form = new FormData();
        form.append('files', new Blob(['x'], { type: 'application/pdf' }), 'cedula.pdf');
        await fetch(`${baseUrl}/drivers/me/documents`, {
          method: 'POST', headers: { Authorization: `Bearer ${driver.token}` }, body: form,
        });
        expect(fs.readdirSync(`${dir}/uploads`)).toHaveLength(1);
        await goOnline(driver);
        const booked = await tripOf(client, { status: 'BOOKED', driverId: driver.id, scheduledAt: new Date(Date.now() + 9e7) });

        expect((await erase(driver)).status).toBe(200);

        expect(fs.readdirSync(`${dir}/uploads`)).toHaveLength(0);
        const doc = await userDoc(driver.id);
        expect(JSON.stringify(doc)).not.toMatch(/gone-driver|cedula|ABC123|Chevrolet|3001112233/);
        expect(doc).toMatchObject({ available: false, isApproved: false, isActiveDriver: false });
        const places = await db.collection('driver_locations').find({}).toArray();
        expect(places.some((p) => String(p.driverId) === driver.id)).toBe(false);
        expect((await call('GET', `/services/${booked}`, client)).body).toMatchObject({ status: 'SCHEDULED', driver: null });
        const pending = (await call('GET', '/drivers/pending', admin)).body;
        expect(pending.some((d: any) => d._id === driver.id)).toBe(false);
        expect((await call('PATCH', `/drivers/${driver.id}/approval`, admin, { approved: true })).status).toBe(404);
        await call('POST', `/services/${booked}/cancel`, client);
      } finally {
        process.chdir(cwd);
      }
    });

    it('undoes a trip requested or booked while the account was being deleted', async () => {
      const { ServicesService } = await import('../src/services/services.service');
      const services = app.get(ServicesService) as any;
      const user = await register('user', 'race@test.co');
      const driver = await approvedDriver('race-driver@test.co');

      const quote = services.quote.bind(services);
      const quoting = jest.spyOn(services, 'quote').mockImplementationOnce(async (dto: unknown) => {
        expect((await erase(user)).status).toBe(200);
        return quote(dto);
      });
      expect((await call('POST', '/services', user, serviceBody())).status).toBe(403);
      expect(await trips().countDocuments({ userId: user.id })).toBe(0);
      quoting.mockRestore();

      const id = await tripOf(client, { status: 'SCHEDULED', scheduledAt: new Date(Date.now() + 9e7) });
      const checking = jest.spyOn(services, 'approvedVehicleType').mockImplementationOnce(async () => {
        expect((await erase(driver)).status).toBe(200);
        return 'FURGON';
      });
      expect((await call('POST', `/services/${id}/book`, driver)).status).toBe(403);
      checking.mockRestore();
      expect((await call('GET', `/services/${id}`, client)).body).toMatchObject({ status: 'SCHEDULED', driver: null });
      await call('POST', `/services/${id}/cancel`, client);
    });

    it('erases who they are even if a file cannot be deleted, and tries again', async () => {
      const driver = await approvedDriver('stuck@test.co');
      const { UsersService } = await import('../src/users/users.service');
      const failing = jest.spyOn(app.get(UsersService), 'deleteDocuments').mockRejectedValueOnce(new Error('storage down'));
      expect((await erase(driver)).status).toBe(200);
      failing.mockRestore();
      const doc = await userDoc(driver.id);
      expect(JSON.stringify(doc)).not.toMatch(/stuck@|3001112233/);
      expect(doc.erasedAt).toBeUndefined();
      await users().updateOne({ _id: doc._id }, { $set: { deletedAt: new Date(Date.now() - 120_000) } });
      const { AccountService } = await import('../src/users/account.service');
      await app.get(AccountService).finishInterrupted();
      expect((await userDoc(driver.id)).erasedAt).toBeInstanceOf(Date);
    });

    it('finishes later a deletion that was interrupted', async () => {
      const user = await register('user', 'halfway@test.co');
      const id = await tripOf(user, {});
      await users().updateOne({ email: 'halfway@test.co' }, { $set: { deletedAt: new Date(Date.now() - 120_000) } });
      // Closed from the first moment, also for signing in.
      expect((await call('GET', '/auth/me', user)).status).toBe(401);
      expect((await call('POST', '/auth/login', undefined, { email: 'halfway@test.co', password: PASSWORD })).status).toBe(401);
      const { AccountService } = await import('../src/users/account.service');
      await app.get(AccountService).finishInterrupted();
      expect(JSON.stringify(await userDoc(user.id))).not.toContain('halfway');
      expect((await trips().findById(id))!.status).toBe('CANCELLED');
    });
  });

  describe('account deletion, later on', () => {
    const erase = (session: Session) => call('POST', '/account/delete', session, { password: PASSWORD });
    const byId = async (id: string) => (await db.collection('users').find({}).toArray()).find((u) => String(u._id) === id)!;

    it('keeps no comment about, nor average of, someone rated after leaving', async () => {
      const user = await register('user', 'rated-late@test.co');
      const { body } = await call('POST', '/services', user, serviceBody());
      await db.models.Service.updateOne({ _id: body._id }, { $set: { status: 'COMPLETED', driverId: driverA.id } });
      expect((await erase(user)).status).toBe(200);
      const rated = await call('POST', `/services/${body._id}/rating`, driverA, { stars: 5, comment: 'Ana del 301' });
      expect(rated.body.stars).toBe(5);
      const [rating] = await db.collection('ratings').find({ serviceId: body._id }).toArray();
      expect(rating.stars).toBe(5);
      expect(rating.comment).toBeUndefined();
      expect((await byId(user.id)).rating).toBe(0);
    });

    it('cannot be blocked by someone taking the replacement email', async () => {
      const user = await register('user', 'predictable@test.co');
      await register('user', `${user.id}@deleted.invalid`);
      expect((await erase(user)).status).toBe(200);
      expect((await byId(user.id)).name).toBe('Usuario eliminado');
    });

    it('gets to every interrupted deletion, however many keep failing', async () => {
      const { AccountService } = await import('../src/users/account.service');
      const { UsersService } = await import('../src/users/users.service');
      const users = db.collection('users');
      const old = new Date(Date.now() - 120_000);
      await users.insertMany(Array.from({ length: 20 }, (_, i) => ({ email: `stuck-${i}@x`, name: 'Stuck', role: 'USER', deletedAt: old })));
      const { insertedId } = await users.insertOne({ email: 'last@x', name: 'Last', role: 'USER', deletedAt: old });
      const files = app.get(UsersService);
      const original = files.deleteDocuments.bind(files);
      const failing = jest.spyOn(files, 'deleteDocuments').mockImplementation(async (id) => {
        if (id !== String(insertedId)) throw new Error('storage down');
        return original(id);
      });
      await app.get(AccountService).finishInterrupted();
      await app.get(AccountService).finishInterrupted();
      failing.mockRestore();
      expect((await byId(String(insertedId))).erasedAt).toBeInstanceOf(Date);
      await users.deleteMany({ deletedAt: old });
    });

    it('does not leave behind a trip whose request failed', async () => {
      const { ServicesService } = await import('../src/services/services.service');
      const model = (app.get(ServicesService) as any).userModel;
      const before = await db.models.Service.countDocuments({ userId: client.id });
      const { exists } = model;
      let calls = 0;
      // The first lookup is the one of the session.
      model.exists = (...args: unknown[]) => {
        calls += 1;
        return calls === 1 ? exists.apply(model, args) : Promise.reject(new Error('database down'));
      };
      try {
        expect((await call('POST', '/services', client, serviceBody())).status).toBe(500);
      } finally {
        delete model.exists;
      }
      expect(calls).toBe(2);
      expect(await db.models.Service.countDocuments({ userId: client.id })).toBe(before);
    });
  });

  it('rate limits credential endpoints', async () => {
    const attempts = await Promise.all(
      Array.from({ length: 25 }, () => call('POST', '/auth/login', undefined, { email: 'x@test.co', password: PASSWORD })),
    );
    expect(attempts.some((a) => a.status === 429)).toBe(true);
  });
});
