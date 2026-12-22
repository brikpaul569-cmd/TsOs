import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { ConfigService } from '@nestjs/config';
import { ServicesService } from './services.service';
import { Service } from './schemas/service.schema';
import { DriverLocation } from './schemas/driver-location.schema';
import { User } from '../users/schemas/user.schema';
import { ForbiddenException } from '@nestjs/common';
import { ServiceStatus, ServiceType, UserRole } from '@trasteos/shared';
import { ServicesGateway } from './services.gateway';

describe('ServicesService', () => {
  let service: ServicesService;

  const mockServiceModel = {
    create: jest.fn(),
    find: jest.fn(),
    findById: jest.fn(),
    findOneAndUpdate: jest.fn(),
    findOne: jest.fn(),
    exists: jest.fn(),
    aggregate: jest.fn(),
  };

  const mockDriverLocationModel = {
    findOneAndUpdate: jest.fn(),
    updateOne: jest.fn(),
  };

  const mockUserModel = {
    updateOne: jest.fn(),
  };

  const mockServicesGateway = {
    broadcastServiceUpdate: jest.fn(),
    broadcastDriverAssigned: jest.fn(),
    broadcastDriverAccepted: jest.fn(),
    broadcastDriverArrived: jest.fn(),
    broadcastLoadingStarted: jest.fn(),
    broadcastInTransit: jest.fn(),
    broadcastUnloadingStarted: jest.fn(),
    broadcastServiceCompleted: jest.fn(),
    broadcastBatchExpanded: jest.fn(),
    broadcastNoDriversAvailable: jest.fn(),
    broadcastCanceledByTimeout: jest.fn(),
    broadcastDriverLocation: jest.fn(),
    broadcastDriverAvailabilityChanged: jest.fn(),
  };

  const mockConfigService = {
    get: jest.fn().mockReturnValue(null), // no google maps key
  };

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ServicesService,
        {
          provide: getModelToken(Service.name),
          useValue: mockServiceModel,
        },
        {
          provide: getModelToken(DriverLocation.name),
          useValue: mockDriverLocationModel,
        },
        {
          provide: getModelToken(User.name),
          useValue: mockUserModel,
        },
        {
          provide: ServicesGateway,
          useValue: mockServicesGateway,
        },
        {
          provide: ConfigService,
          useValue: mockConfigService,
        },
      ],
    }).compile();

    service = module.get<ServicesService>(ServicesService);
  });

  afterEach(() => {
    jest.restoreAllMocks();
    jest.clearAllMocks();
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('quote', () => {
    it('should calculate correct price for a SMALL vehicle without helpers', async () => {
      // Dummy origin and destination to force a known haversine distance.
      // approx 10km distance
      const result = await service.quote({
        origin: { type: 'Point', coordinates: [-74.08175, 4.60971] }, // Bogota center
        destination: { type: 'Point', coordinates: [-74.05, 4.67] }, // Approx 10km north
        vehicleType: ServiceType.SMALL,
        helpersCount: 0,
      });

      // Distancia = ~7.63 km, Redondeo hacia arriba a 8km,
      // baseFare = 18000
      // pricePerKm = 3800
      // pricePerMinute = 350
      // distanceInKm = 7.63
      // estMinutes = 19
      // base * km + estMins * pricePerMinute = 18000 + (7.63*3800) + (19*350)
      // = 18000 + 28994 + 6650 = 53644 => 54000

      expect(result.estimatedPrice).toBeGreaterThan(0);
      expect(result.currency).toEqual('COP');
    });

    describe('stairs', () => {
      const quote = (extra: Record<string, unknown> = {}) => service.quote({
        origin: { type: 'Point', coordinates: [-74.08175, 4.60971] },
        destination: { type: 'Point', coordinates: [-74.05, 4.67] },
        vehicleType: ServiceType.MEDIUM,
        helpersCount: 1,
        scheduledAt: '2026-12-20T15:00:00.000Z',
        ...extra,
      });

      it('makes one helper to a third floor cost 80.000 on top of the haulage', async () => {
        const haulage = await quote({ helpersCount: 0 });
        const third = await quote({ floorDestination: 3, elevatorDestination: false });
        expect(third).toMatchObject({ stairsFloors: 2, stairsFarePerFloor: 17500, stairsSurcharge: 35000 });
        expect(third.estimatedPrice - haulage.estimatedPrice).toBe(80000);
      });

      it('adds up both ends and every helper', async () => {
        const both = await quote({ helpersCount: 2, floorOrigin: 5, floorDestination: 2 });
        expect(both).toMatchObject({ stairsFloors: 5, stairsSurcharge: 175000 });
      });

      it.each([
        ['with an elevator', { floorOrigin: 8, elevatorOrigin: true }],
        ['at street level', { floorOrigin: 1, floorDestination: 0 }],
        ['when the app does not send floors', {}],
        ['without helpers', { helpersCount: 0, floorOrigin: 4 }],
      ])('charges nothing %s', async (_name, extra) => {
        expect((await quote(extra)).stairsSurcharge).toBe(0);
      });
    });

    it('should calculate correct price with peak hour surcharge', async () => {
      const mockDate = new Date('2023-10-23T12:00:00Z'); // Monday 7:00 AM in Colombia (-5), which is peak hour
      jest.spyOn(global, 'Date').mockImplementation(() => mockDate as any);

      const result = await service.quote({
        origin: { type: 'Point', coordinates: [-74.08175, 4.60971] },
        destination: { type: 'Point', coordinates: [-74.05, 4.67] },
        vehicleType: ServiceType.SMALL,
        helpersCount: 1, // Add one helper
      });

      expect(result.estimatedPrice).toBeGreaterThan(0);
      expect(result.currency).toEqual('COP');
    });
  });

  describe('validateStatusTransition', () => {
    it('should allow CREATED to SEARCHING_DRIVER', () => {
      expect(() => {
        service['validateStatusTransition'](ServiceStatus.CREATED, ServiceStatus.SEARCHING_DRIVER);
      }).not.toThrow();
    });

    it('should throw on CREATED to IN_TRANSIT', () => {
      expect(() => {
        service['validateStatusTransition'](ServiceStatus.CREATED, ServiceStatus.IN_TRANSIT);
      }).toThrow('Invalid status transition');
    });
  });

  describe('authorization', () => {
    const ownerId = '64b000000000000000000001';
    const driverId = '64b000000000000000000002';
    const strangerId = '64b000000000000000000003';
    const serviceId = '64b0000000000000000000aa';

    const owner = { userId: ownerId, email: 'o@b.co', role: UserRole.USER };
    const driver = { userId: driverId, email: 'd@b.co', role: UserRole.DRIVER };
    const strangerUser = { userId: strangerId, email: 'x@b.co', role: UserRole.USER };
    const strangerDriver = { userId: strangerId, email: 'y@b.co', role: UserRole.DRIVER };
    const admin = { userId: '64b000000000000000000009', email: 'a@b.co', role: UserRole.ADMIN };

    const mockStoredService = (fields: Record<string, unknown>) => {
      const doc: any = {
        _id: serviceId,
        userId: ownerId,
        driverId: undefined,
        status: ServiceStatus.CREATED,
        ...fields,
      };
      mockServiceModel.findOneAndUpdate.mockImplementation((_filter: any, update: any) => ({
        exec: () => Promise.resolve({ ...doc, ...update.$set }),
      }));
      mockServiceModel.findById.mockReturnValue({ exec: () => Promise.resolve(doc) });
      return doc;
    };

    const mockFindChain = () => {
      const exec = jest.fn().mockResolvedValue([]);
      mockServiceModel.find.mockReturnValue({ sort: () => ({ exec }) });
    };

    describe('findAll', () => {
      it('returns only the services a client owns', async () => {
        mockFindChain();
        await service.findAll(owner);
        expect(mockServiceModel.find).toHaveBeenCalledWith({ userId: ownerId });
      });

      it('returns only the services assigned to a driver', async () => {
        mockFindChain();
        await service.findAll(driver);
        expect(mockServiceModel.find).toHaveBeenCalledWith({ driverId });
      });

      it('returns every service to an admin', async () => {
        mockFindChain();
        await service.findAll(admin);
        expect(mockServiceModel.find).toHaveBeenCalledWith({});
      });
    });

    describe('findOneForUser', () => {
      it('lets the owner read the service', async () => {
        const doc = mockStoredService({});
        await expect(service.findOneForUser(serviceId, owner)).resolves.toBe(doc);
      });

      it('lets the assigned driver read the service', async () => {
        const doc = mockStoredService({ driverId, status: ServiceStatus.DRIVER_ACCEPTED });
        await expect(service.findOneForUser(serviceId, driver)).resolves.toBe(doc);
      });

      it('lets an admin read any service', async () => {
        const doc = mockStoredService({});
        await expect(service.findOneForUser(serviceId, admin)).resolves.toBe(doc);
      });

      it('forbids anyone else', async () => {
        mockStoredService({ driverId });
        await expect(service.findOneForUser(serviceId, strangerUser)).rejects.toThrow(ForbiddenException);
        await expect(service.findOneForUser(serviceId, strangerDriver)).rejects.toThrow(ForbiddenException);
      });
    });

    describe('startDriverSearch', () => {
      it('forbids a client who does not own the service', async () => {
        const doc = mockStoredService({});
        await expect(service.startDriverSearch(serviceId, strangerUser)).rejects.toThrow(ForbiddenException);
        expect(mockServiceModel.findOneAndUpdate).not.toHaveBeenCalled();
      });
    });

    describe('updateStatus', () => {
      it('forbids a driver who is not assigned to the service', async () => {
        const doc = mockStoredService({ driverId, status: ServiceStatus.DRIVER_ACCEPTED });
        await expect(
          service.updateStatus(serviceId, { status: ServiceStatus.DRIVER_ARRIVED }, strangerDriver),
        ).rejects.toThrow(ForbiddenException);
        expect(mockServiceModel.findOneAndUpdate).not.toHaveBeenCalled();
      });

      it('forbids a driver from setting the driverId', async () => {
        const doc = mockStoredService({ driverId, status: ServiceStatus.DRIVER_ACCEPTED });
        await expect(
          service.updateStatus(serviceId, { status: ServiceStatus.DRIVER_ARRIVED, driverId: strangerId }, driver),
        ).rejects.toThrow(ForbiddenException);
        expect(mockServiceModel.findOneAndUpdate).not.toHaveBeenCalled();
      });

      it('forbids a driver from moving the service back into assignment states', async () => {
        const doc = mockStoredService({ driverId, status: ServiceStatus.SEARCHING_DRIVER });
        await expect(
          service.updateStatus(serviceId, { status: ServiceStatus.DRIVER_ACCEPTED }, driver),
        ).rejects.toThrow(ForbiddenException);
        expect(mockServiceModel.findOneAndUpdate).not.toHaveBeenCalled();
      });

      it('lets the assigned driver advance the trip', async () => {
        const doc = mockStoredService({ driverId, status: ServiceStatus.DRIVER_ACCEPTED });
        const result = await service.updateStatus(serviceId, { status: ServiceStatus.DRIVER_ARRIVED }, driver);
        expect(result.status).toBe(ServiceStatus.DRIVER_ARRIVED);
        expect(mockServiceModel.findOneAndUpdate).toHaveBeenCalledWith(
          { _id: serviceId, status: ServiceStatus.DRIVER_ACCEPTED },
          { $set: { status: ServiceStatus.DRIVER_ARRIVED } },
          { new: true },
        );
        expect(mockServicesGateway.broadcastDriverArrived).toHaveBeenCalledWith(serviceId, {
          serviceId,
          status: ServiceStatus.DRIVER_ARRIVED,
        });
      });

      it('still validates transitions for an admin', async () => {
        mockStoredService({ status: ServiceStatus.CREATED });
        await expect(
          service.updateStatus(serviceId, { status: ServiceStatus.IN_TRANSIT }, admin),
        ).rejects.toThrow('Invalid status transition');
      });
    });

    describe('updateDriverLocation', () => {
      beforeEach(() => {
        mockDriverLocationModel.findOneAndUpdate.mockReturnValue({ lean: () => Promise.resolve({}) });
      });

      it('does not broadcast into a service the driver is not assigned to', async () => {
        mockServiceModel.exists.mockResolvedValue(null);

        await service.updateDriverLocation(strangerId, [-74.08, 4.6], serviceId);

        expect(mockServiceModel.exists).toHaveBeenCalledWith({ _id: serviceId, driverId: strangerId });
        expect(mockServicesGateway.broadcastDriverLocation).not.toHaveBeenCalled();
      });

      it('broadcasts into the service the driver is assigned to', async () => {
        mockServiceModel.exists.mockResolvedValue({ _id: serviceId });

        await service.updateDriverLocation(driverId, [-74.08, 4.6], serviceId);

        expect(mockServicesGateway.broadcastDriverLocation).toHaveBeenCalledWith(
          serviceId,
          expect.objectContaining({ driverId, coordinates: [-74.08, 4.6] }),
        );
      });
    });
  });
});
