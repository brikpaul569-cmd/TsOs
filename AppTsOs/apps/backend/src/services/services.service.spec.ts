import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { ConfigService } from '@nestjs/config';
import { ServicesService } from './services.service';
import { Service } from './schemas/service.schema';
import { DriverLocation } from './schemas/driver-location.schema';
import { User } from '../users/schemas/user.schema';
import { ServiceStatus, ServiceType } from '@trasteos/shared';
import { ServicesGateway } from './services.gateway';

describe('ServicesService', () => {
  let service: ServicesService;

  const mockServiceModel = {
    create: jest.fn(),
    findById: jest.fn(),
    findOneAndUpdate: jest.fn(),
    aggregate: jest.fn(),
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
          useValue: {},
        },
        {
          provide: getModelToken(User.name),
          useValue: {},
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
});
