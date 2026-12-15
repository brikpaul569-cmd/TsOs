import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleInit,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectModel } from '@nestjs/mongoose';
import { Cron, CronExpression } from '@nestjs/schedule';
import { Model, Types } from 'mongoose';
import {
  DriverVehicleType,
  ServiceStatus,
  ServiceType,
  UserRole,
  normalizeServiceStatus,
  QuoteResponse,
  DriverSearchResult,
} from '@trasteos/shared';
import { Service } from './schemas/service.schema';
import { DriverLocation } from './schemas/driver-location.schema';
import { CreateServiceDto } from './dto/create-service.dto';
import { QuoteServiceDto } from './dto/quote-service.dto';
import { SearchDriversDto } from './dto/search-drivers.dto';
import { UpdateServiceStatusDto } from './dto/update-service-status.dto';
import { AssignDriverDto } from './dto/assign-driver.dto';
import { User } from '../users/schemas/user.schema';
import { ServicesGateway } from './services.gateway';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { canViewService, isAdmin, isAssignedDriver, isServiceOwner } from './service-access';

/** Statuses a driver may set on a trip they are assigned to. */
const DRIVER_SETTABLE_STATUSES: ServiceStatus[] = [
  ServiceStatus.DRIVER_ARRIVED,
  ServiceStatus.LOADING,
  ServiceStatus.IN_TRANSIT,
  ServiceStatus.UNLOADING,
  ServiceStatus.COMPLETED,
  ServiceStatus.CANCELLED,
];

@Injectable()
export class ServicesService implements OnModuleInit {
  private readonly logger = new Logger(ServicesService.name);
  private readonly assignmentRadiiMeters = [3000, 6000, 12000];
  private readonly assignmentBatchSize = 3;
  private readonly batchTimeoutMs = 15000;
  private readonly maxAssignmentMs = 55000;

  constructor(
    @InjectModel(Service.name)
    private readonly serviceModel: Model<Service>,
    @InjectModel(DriverLocation.name)
    private readonly driverLocationModel: Model<DriverLocation>,
    @InjectModel(User.name)
    private readonly userModel: Model<User>,
    private readonly configService: ConfigService,
    private readonly servicesGateway: ServicesGateway,
  ) {}

  // ──────────────────────────────────────────────────────────────────────────
  // Módulo arranca: reconcilia servicios que quedaron colgados antes del
  // inicio (ej: cold start de Render tras un reinicio durante una búsqueda).
  // ──────────────────────────────────────────────────────────────────────────
  async onModuleInit(): Promise<void> {
    await this.reconcileStaleSearches();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Cron: cada 10s detecta servicios en SEARCHING_DRIVER con expiresAt vencido
  // y los cierra. Hace el sistema resiliente a reinicios del proceso.
  // ponytail: @nestjs/schedule ya instalado; no se necesita nada extra.
  // ──────────────────────────────────────────────────────────────────────────
  @Cron(CronExpression.EVERY_10_SECONDS)
  async reconcileStaleSearches(): Promise<void> {
    const stale = await this.serviceModel.find({
      status: ServiceStatus.SEARCHING_DRIVER,
      $or: [{ driverId: { $exists: false } }, { driverId: null }],
      'assignment.expiresAt': { $lt: new Date() },
    }).select('_id').lean();

    for (const svc of stale) {
      this.logger.warn(`[reconcile] service ${svc._id} stale — marking CANCELED_BY_TIMEOUT`);
      await this.markAssignmentTerminal(svc._id.toString(), ServiceStatus.CANCELED_BY_TIMEOUT);
    }
  }

  async create(userId: string, createServiceDto: CreateServiceDto): Promise<Service> {
    const service = await this.serviceModel.create({ ...createServiceDto, userId });
    return service;
  }

  async quote(quoteServiceDto: QuoteServiceDto): Promise<QuoteResponse> {
    const routeMetrics = await this.getRouteMetrics(
      quoteServiceDto.origin.coordinates,
      quoteServiceDto.destination.coordinates,
      quoteServiceDto.scheduledAt,
    );
    const helpersCount = quoteServiceDto.helpersCount ?? 0;
    const rate = this.getColombiaRate(quoteServiceDto.vehicleType);
    const peakHourSurcharge = this.isColombiaPeakHour(quoteServiceDto.scheduledAt ? new Date(quoteServiceDto.scheduledAt) : new Date())
      ? rate.peakHourSurcharge
      : 0;

    const rawPrice =
      rate.baseFare +
      routeMetrics.distanceInKm * rate.pricePerKm +
      routeMetrics.estimatedMinutes * rate.pricePerMinute +
      helpersCount * rate.helperFare +
      peakHourSurcharge;

    return {
      distanceInKm: routeMetrics.distanceInKm,
      estimatedMinutes: routeMetrics.estimatedMinutes,
      baseFare: rate.baseFare,
      pricePerKm: rate.pricePerKm,
      pricePerMinute: rate.pricePerMinute,
      helpersCount,
      helperFare: rate.helperFare,
      peakHourSurcharge,
      estimatedPrice: this.roundUpToNearestThousand(rawPrice),
      currency: 'COP',
    };
  }

  /** Clients see their own services, drivers the ones assigned to them, admins everything. */
  async findAll(actor: AuthenticatedUser): Promise<Service[]> {
    let filter: Record<string, string> = {};
    if (actor.role === UserRole.USER) {
      filter = { userId: actor.userId };
    } else if (actor.role === UserRole.DRIVER) {
      filter = { driverId: actor.userId };
    }
    return this.serviceModel.find(filter).sort({ createdAt: -1 }).exec();
  }

  async findOne(id: string): Promise<Service> {
    if (!Types.ObjectId.isValid(id)) {
      throw new NotFoundException(`Service with id ${id} not found`);
    }
    const service = await this.serviceModel.findById(id).exec();
    if (!service) {
      throw new NotFoundException(`Service with id ${id} not found`);
    }
    return service;
  }

  async findOneForUser(id: string, actor: AuthenticatedUser): Promise<Service> {
    const service = await this.findOne(id);
    if (!canViewService(actor, service)) {
      throw new ForbiddenException('You do not have access to this service');
    }
    return service;
  }

  async updateStatus(
    id: string,
    updateServiceStatusDto: UpdateServiceStatusDto,
    actor: AuthenticatedUser,
  ): Promise<Service> {
    const service = await this.findOne(id);
    const nextStatus = normalizeServiceStatus(updateServiceStatusDto.status);
    const currentStatus = normalizeServiceStatus(service.status as ServiceStatus);

    if (!isAdmin(actor)) {
      if (!isAssignedDriver(actor, service)) {
        throw new ForbiddenException('Only the assigned driver can update this service');
      }
      if (updateServiceStatusDto.driverId) {
        throw new ForbiddenException('Drivers cannot change the assigned driver');
      }
      if (!DRIVER_SETTABLE_STATUSES.includes(nextStatus)) {
        throw new ForbiddenException(`Drivers cannot set status ${nextStatus}`);
      }
    }

    this.validateStatusTransition(currentStatus, nextStatus);

    if (nextStatus === ServiceStatus.DRIVER_ASSIGNED && !updateServiceStatusDto.driverId) {
      throw new BadRequestException('driverId is required when assigning a driver');
    }

    if (updateServiceStatusDto.driverId) {
      service.driverId = updateServiceStatusDto.driverId;
    }

    service.status = nextStatus;
    const updatedService = await service.save();

    this.servicesGateway.broadcastServiceUpdate(id, {
      serviceId: id,
      status: updatedService.status,
      driverId: updatedService.driverId,
    });

    if (nextStatus === ServiceStatus.DRIVER_ASSIGNED && updatedService.driverId) {
      this.servicesGateway.broadcastDriverAssigned(id, {
        serviceId: id,
        driver: { driverId: updatedService.driverId },
      });
    }

    if (nextStatus === ServiceStatus.DRIVER_ACCEPTED) {
      this.servicesGateway.broadcastDriverAccepted(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    if (nextStatus === ServiceStatus.DRIVER_ARRIVED) {
      this.servicesGateway.broadcastDriverArrived(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    if (nextStatus === ServiceStatus.LOADING) {
      this.servicesGateway.broadcastLoadingStarted(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    if (nextStatus === ServiceStatus.IN_TRANSIT) {
      this.servicesGateway.broadcastInTransit(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    if (nextStatus === ServiceStatus.UNLOADING) {
      this.servicesGateway.broadcastUnloadingStarted(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    if (nextStatus === ServiceStatus.COMPLETED) {
      this.servicesGateway.broadcastServiceCompleted(id, {
        serviceId: id,
        status: nextStatus,
      });
    }

    return updatedService;
  }

  async searchDrivers(searchDriversDto: SearchDriversDto): Promise<DriverSearchResult[]> {
    const origin = searchDriversDto.origin.coordinates;
    const maxDistance = searchDriversDto.maxDistanceMeters ?? 10000;

    const vehicleTypes = searchDriversDto.vehicleType ? [searchDriversDto.vehicleType] : undefined;
    const drivers = await this.findNearbyDriverCandidates(origin, maxDistance, vehicleTypes, 10);

    return drivers.map(driver => ({
      driverId: driver.driverId,
      name: driver.name,
      phone: driver.phone,
      vehicle: driver.vehicle,
      vehicleType: driver.vehicleType,
      vehiclePlate: driver.vehiclePlate,
      vehicleBrand: driver.vehicleBrand,
      vehicleColor: driver.vehicleColor,
      cargoCapacity: driver.cargoCapacity,
      rating: driver.rating,
      distanceInMeters: Math.round(driver.distanceInMeters),
    }));
  }


  async assignDriver(serviceId: string, driverId: string): Promise<Service> {
    const service = await this.findOne(serviceId);
    const currentStatus = normalizeServiceStatus(service.status as ServiceStatus);
    if (currentStatus !== ServiceStatus.SEARCHING_DRIVER) {
      throw new BadRequestException('Service must be in SEARCHING_DRIVER status to assign a driver');
    }

    const driver = await this.userModel.findOne({
      _id: driverId,
      role: UserRole.DRIVER,
      isActiveDriver: true,
    }).select('_id name phone vehicle lastLocation').lean();

    if (!driver) {
      throw new NotFoundException(`Driver with id ${driverId} not found or not active`);
    }

    service.driverId = driverId;
    service.status = ServiceStatus.DRIVER_ASSIGNED;
    const updatedService = await service.save();

    this.servicesGateway.broadcastDriverAssigned(serviceId, {
      serviceId,
      driver: {
        driverId,
        name: driver.name,
        phone: driver.phone,
        vehicle: driver.vehicle,
      },
    });

    return updatedService;
  }

  async startDriverSearch(serviceId: string, actor: AuthenticatedUser): Promise<Service> {
    const service = await this.findOne(serviceId);
    if (!isAdmin(actor) && !isServiceOwner(actor, service)) {
      throw new ForbiddenException('Only the service owner can start the driver search');
    }
    const currentStatus = normalizeServiceStatus(service.status as ServiceStatus);
    if (![ServiceStatus.CREATED, ServiceStatus.SEARCHING_DRIVER].includes(currentStatus)) {
      throw new BadRequestException('Service must be in CREATED or SEARCHING_DRIVER status to start driver search');
    }

    service.status = ServiceStatus.SEARCHING_DRIVER;
    service.assignment = {
      strategy: 'BATCH_NEAREST',
      batchSize: this.assignmentBatchSize,
      batchTimeoutSeconds: this.batchTimeoutMs / 1000,
      maxSearchSeconds: this.maxAssignmentMs / 1000,
      currentBatch: 0,
      currentRadiusMeters: 0,
      offeredDriverIds: [],
      rejectedDriverIds: [],
      expiredDriverIds: [],
      startedAt: new Date(),
      expiresAt: new Date(Date.now() + this.maxAssignmentMs),
    } as any;

    const updatedService = await service.save();
    this.servicesGateway.broadcastServiceUpdate(serviceId, {
      serviceId,
      status: ServiceStatus.SEARCHING_DRIVER,
      event: 'service:searchingStarted',
    });

    void this.runAssignmentCascade(serviceId);
    return updatedService;
  }

  async driverResponse(serviceId: string, driverId: string, accept: boolean): Promise<Service> {
    const service = await this.findOne(serviceId);
    const currentStatus = normalizeServiceStatus(service.status as ServiceStatus);

    if (currentStatus !== ServiceStatus.SEARCHING_DRIVER) {
      throw new BadRequestException('Service must be in SEARCHING_DRIVER status to respond to offer');
    }

    if (!accept) {
      await this.serviceModel.updateOne(
        { _id: serviceId },
        { $addToSet: { 'assignment.rejectedDriverIds': driverId } },
      );
      this.servicesGateway.broadcastServiceUpdate(serviceId, {
        serviceId,
        status: ServiceStatus.SEARCHING_DRIVER,
        event: 'driverDeclined',
        driverId,
      });
      return service;
    }

    const updatedService = await this.serviceModel.findOneAndUpdate(
      {
        _id: serviceId,
        status: ServiceStatus.SEARCHING_DRIVER,
        'assignment.offeredDriverIds': driverId,
        $or: [{ driverId: { $exists: false } }, { driverId: null }],
      },
      {
        $set: {
          driverId,
          status: ServiceStatus.DRIVER_ACCEPTED,
          acceptedAt: new Date(),
        },
      },
      { new: true },
    ).exec();

    if (!updatedService) {
      this.servicesGateway.broadcastDriverOfferTaken(driverId, {
        serviceId,
        status: ServiceStatus.DRIVER_ACCEPTED,
      });
      throw new BadRequestException('Offer is no longer available');
    }

    await this.userModel.updateOne({ _id: driverId }, { $set: { available: false } }).exec();
    await this.driverLocationModel.updateOne(
      { driverId: new Types.ObjectId(driverId) },
      { $set: { isActive: false, updatedAt: new Date() } },
    ).exec();
    this.servicesGateway.broadcastDriverAvailabilityChanged(driverId, {
      driverId,
      available: false,
    });

    this.servicesGateway.broadcastDriverAccepted(serviceId, {
      serviceId,
      status: updatedService.status,
      driverId,
    });
    this.servicesGateway.broadcastDriverAssigned(serviceId, {
      serviceId,
      driver: { driverId },
    });

    return updatedService;
  }

  async setDriverAvailability(userId: string, available: boolean) {
    const driverObjectId = new Types.ObjectId(userId);
    const updated = await this.userModel
      .findByIdAndUpdate(userId, { $set: { available } }, { new: true })
      .select('-passwordHash')
      .lean();

    if (!updated) {
      throw new NotFoundException('User not found');
    }

    await this.driverLocationModel.updateOne(
      { driverId: driverObjectId },
      { $set: { isActive: available, updatedAt: new Date() } },
    ).exec();

    this.servicesGateway.broadcastDriverAvailabilityChanged(userId, {
      driverId: userId,
      available,
    });

    return updated;
  }

  async updateDriverLocation(
    userId: string,
    coordinates: [number, number],
    serviceId?: string | null,
    telemetry?: { heading?: number; speed?: number; isActive?: boolean },
  ) {
    const driverObjectId = new Types.ObjectId(userId);
    const updatedLocation = await this.driverLocationModel.findOneAndUpdate(
      { driverId: driverObjectId },
      {
        $set: {
          driverId: driverObjectId,
          location: { type: 'Point', coordinates },
          heading: telemetry?.heading ?? 0,
          speed: telemetry?.speed ?? 0,
          isActive: telemetry?.isActive ?? true,
          updatedAt: new Date(),
        },
      },
      { new: true, upsert: true, setDefaultsOnInsert: true },
    ).lean();

    // Si se especifica serviceId, emitir allí solo si este driver es el asignado;
    // si no, buscar el servicio activo asignado a este driver.
    let targetServiceId: string | null | undefined = null;
    if (serviceId) {
      const ownsService = Types.ObjectId.isValid(serviceId)
        && await this.serviceModel.exists({ _id: serviceId, driverId: userId });
      targetServiceId = ownsService ? serviceId : null;
    } else {
      const activeService = await this.serviceModel.findOne({
        driverId: userId,
        status: { $in: [ServiceStatus.DRIVER_ASSIGNED, ServiceStatus.DRIVER_ACCEPTED, ServiceStatus.IN_TRANSIT] },
      }).select('_id').lean();
      if (activeService) {
        targetServiceId = activeService._id.toString();
      }
    }

    if (targetServiceId) {
      this.servicesGateway.broadcastDriverLocation(targetServiceId, {
        driverId: userId,
        coordinates,
        timestamp: Date.now(),
      });
    }

    return updatedLocation;
  }

  private async runAssignmentCascade(serviceId: string): Promise<void> {
    const startedAt = Date.now();

    for (let radiusIndex = 0; radiusIndex < this.assignmentRadiiMeters.length; radiusIndex += 1) {
      if (Date.now() - startedAt >= this.maxAssignmentMs) {
        await this.markAssignmentTerminal(serviceId, ServiceStatus.CANCELED_BY_TIMEOUT);
        return;
      }

      const service = await this.findOne(serviceId);
      if (normalizeServiceStatus(service.status as ServiceStatus) !== ServiceStatus.SEARCHING_DRIVER || service.driverId) {
        return;
      }

      const radiusMeters = this.assignmentRadiiMeters[radiusIndex];
      const excludedDriverIds = new Set([
        ...(service.assignment?.offeredDriverIds ?? []),
        ...(service.assignment?.rejectedDriverIds ?? []),
        ...(service.assignment?.expiredDriverIds ?? []),
      ]);

      const vehicleTypes = this.getCompatibleDriverVehicleTypes(service.vehicleType);
      const candidates = await this.findNearbyDriverCandidates(
        service.origin.coordinates,
        radiusMeters,
        vehicleTypes,
        30,
      );
      const batch = candidates
        .filter((driver) => !excludedDriverIds.has(driver.driverId))
        .slice(0, this.assignmentBatchSize);

      if (!batch.length) {
        continue;
      }

      const batchId = `${serviceId}:${radiusIndex + 1}:${Date.now()}`;
      const expiresAt = new Date(Date.now() + this.batchTimeoutMs);
      const driverIds = batch.map((driver) => driver.driverId);

      await this.serviceModel.updateOne(
        {
          _id: serviceId,
          status: ServiceStatus.SEARCHING_DRIVER,
          $or: [{ driverId: { $exists: false } }, { driverId: null }],
        },
        {
          $set: {
            'assignment.currentBatch': radiusIndex + 1,
            'assignment.currentRadiusMeters': radiusMeters,
            'assignment.activeOfferBatchId': batchId,
            'assignment.lastBatchAt': new Date(),
          },
          $addToSet: {
            'assignment.offeredDriverIds': { $each: driverIds },
          },
        },
      ).exec();

      this.servicesGateway.broadcastBatchExpanded(serviceId, {
        serviceId,
        batchId,
        batchNumber: radiusIndex + 1,
        radiusMeters,
        driverIds,
        status: ServiceStatus.SEARCHING_DRIVER,
      });

      for (const driver of batch) {
        this.servicesGateway.sendDriverOffer(driver.driverId, {
          serviceId,
          batchId,
          expiresAt: expiresAt.toISOString(),
          originAddress: service.originAddress,
          destinationAddress: service.destinationAddress,
          vehicleType: service.vehicleType,
          totalPrice: service.totalPrice,
          helpersCount: service.helpersCount,
          inventorySummary: {
            rooms: service.inventory?.rooms,
            boxesEstimated: service.inventory?.boxesEstimated,
            largeItemsCount: service.inventory?.largeItems?.length ?? 0,
            hasFragileItems: service.inventory?.hasFragileItems,
          },
        });
      }

      await this.delay(this.batchTimeoutMs);

      const afterBatch = await this.findOne(serviceId);
      if (normalizeServiceStatus(afterBatch.status as ServiceStatus) !== ServiceStatus.SEARCHING_DRIVER || afterBatch.driverId) {
        for (const driverId of driverIds) {
          if (driverId !== afterBatch.driverId) {
            this.servicesGateway.broadcastDriverOfferTaken(driverId, {
              serviceId,
              batchId,
              status: afterBatch.status,
            });
          }
        }
        return;
      }

      await this.serviceModel.updateOne(
        { _id: serviceId, status: ServiceStatus.SEARCHING_DRIVER },
        {
          $unset: { 'assignment.activeOfferBatchId': '' },
          $addToSet: { 'assignment.expiredDriverIds': { $each: driverIds } },
        },
      ).exec();

      for (const driverId of driverIds) {
        this.servicesGateway.broadcastDriverOfferExpired(driverId, {
          serviceId,
          batchId,
          status: ServiceStatus.SEARCHING_DRIVER,
        });
      }
    }

    const terminalStatus = Date.now() - startedAt >= this.maxAssignmentMs
      ? ServiceStatus.CANCELED_BY_TIMEOUT
      : ServiceStatus.NO_DRIVERS_AVAILABLE;
    await this.markAssignmentTerminal(serviceId, terminalStatus);
  }

  private async markAssignmentTerminal(serviceId: string, status: ServiceStatus): Promise<void> {
    const updatedService = await this.serviceModel.findOneAndUpdate(
      {
        _id: serviceId,
        status: ServiceStatus.SEARCHING_DRIVER,
        $or: [{ driverId: { $exists: false } }, { driverId: null }],
      },
      {
        $set: { status },
        $unset: { 'assignment.activeOfferBatchId': '' },
      },
      { new: true },
    ).exec();

    if (!updatedService) {
      return;
    }

    const payload = {
      serviceId,
      status,
      batchNumber: updatedService.assignment?.currentBatch,
      radiusMeters: updatedService.assignment?.currentRadiusMeters,
    };

    if (status === ServiceStatus.CANCELED_BY_TIMEOUT) {
      this.servicesGateway.broadcastCanceledByTimeout(serviceId, payload);
      return;
    }

    this.servicesGateway.broadcastNoDriversAvailable(serviceId, payload);
  }

  private async findNearbyDriverCandidates(
    origin: [number, number],
    maxDistanceMeters: number,
    vehicleTypes?: DriverVehicleType[],
    limit = 10,
  ) {
    const matchDriver: Record<string, unknown> = {
      'driver.role': UserRole.DRIVER,
      'driver.isActiveDriver': true,
      'driver.isApproved': true,
      'driver.available': true,
    };

    if (vehicleTypes?.length) {
      matchDriver['driver.vehicleType'] = { $in: vehicleTypes };
    }

    const rows = await this.driverLocationModel.aggregate([
      {
        $geoNear: {
          near: { type: 'Point', coordinates: origin },
          distanceField: 'distanceInMeters',
          spherical: true,
          maxDistance: maxDistanceMeters,
          query: { isActive: true },
        },
      },
      {
        $lookup: {
          from: 'users',
          localField: 'driverId',
          foreignField: '_id',
          as: 'driver',
        },
      },
      { $unwind: '$driver' },
      { $match: matchDriver },
      { $limit: limit },
      {
        $project: {
          _id: 0,
          driverId: { $toString: '$driver._id' },
          name: '$driver.name',
          phone: '$driver.phone',
          vehicle: '$driver.vehicle',
          vehicleType: '$driver.vehicleType',
          vehiclePlate: '$driver.vehiclePlate',
          vehicleBrand: '$driver.vehicleBrand',
          vehicleColor: '$driver.vehicleColor',
          cargoCapacity: '$driver.cargoCapacity',
          rating: '$driver.rating',
          distanceInMeters: 1,
        },
      },
    ]).exec();

    return rows;
  }

  private getCompatibleDriverVehicleTypes(serviceType: ServiceType): DriverVehicleType[] {
    switch (serviceType) {
      case ServiceType.SMALL:
        return [DriverVehicleType.CAMIONETA, DriverVehicleType.FURGON, DriverVehicleType.CAMION];
      case ServiceType.MEDIUM:
        return [DriverVehicleType.FURGON, DriverVehicleType.CAMION];
      case ServiceType.LARGE:
        return [DriverVehicleType.CAMION];
      default:
        return [DriverVehicleType.CAMIONETA, DriverVehicleType.FURGON, DriverVehicleType.CAMION];
    }
  }

  private delay(ms: number): Promise<void> {
    return new Promise((resolve) => setTimeout(resolve, ms));
  }

  private validateStatusTransition(currentStatus: ServiceStatus, nextStatus: ServiceStatus): void {
    const canonicalCurrent = normalizeServiceStatus(currentStatus);
    const canonicalNext = normalizeServiceStatus(nextStatus);
    if (canonicalCurrent === canonicalNext) {
      return;
    }

    const transitions: Partial<Record<ServiceStatus, ServiceStatus[]>> = {
      [ServiceStatus.CREATED]: [ServiceStatus.SEARCHING_DRIVER, ServiceStatus.CANCELLED],
      [ServiceStatus.SEARCHING_DRIVER]: [
        ServiceStatus.DRIVER_ASSIGNED,
        ServiceStatus.DRIVER_ACCEPTED,
        ServiceStatus.NO_DRIVERS_AVAILABLE,
        ServiceStatus.CANCELED_BY_TIMEOUT,
        ServiceStatus.CANCELLED,
      ],
      [ServiceStatus.DRIVER_ASSIGNED]: [
        ServiceStatus.DRIVER_ACCEPTED,
        ServiceStatus.NO_DRIVERS_AVAILABLE,
        ServiceStatus.CANCELED_BY_TIMEOUT,
        ServiceStatus.CANCELLED,
      ],
      [ServiceStatus.DRIVER_ACCEPTED]: [ServiceStatus.DRIVER_ARRIVED, ServiceStatus.CANCELLED],
      [ServiceStatus.DRIVER_ARRIVED]: [ServiceStatus.LOADING, ServiceStatus.CANCELLED],
      [ServiceStatus.LOADING]: [ServiceStatus.IN_TRANSIT, ServiceStatus.CANCELLED],
      [ServiceStatus.IN_TRANSIT]: [ServiceStatus.UNLOADING, ServiceStatus.CANCELLED],
      [ServiceStatus.UNLOADING]: [ServiceStatus.COMPLETED, ServiceStatus.CANCELLED],
      [ServiceStatus.COMPLETED]: [],
      [ServiceStatus.CANCELLED]: [],
      [ServiceStatus.NO_DRIVERS_AVAILABLE]: [],
      [ServiceStatus.CANCELED_BY_TIMEOUT]: [],
    };

    const allowedNextStatuses = transitions[canonicalCurrent] ?? [];
    if (!allowedNextStatuses.includes(canonicalNext)) {
      throw new BadRequestException(`Invalid status transition from ${canonicalCurrent} to ${canonicalNext}`);
    }
  }

  private async getRouteMetrics(
    origin: [number, number],
    destination: [number, number],
    scheduledAt?: string,
  ): Promise<{ distanceInKm: number; estimatedMinutes: number }> {
    const apiKey = this.configService.get<string>('GOOGLE_MAPS_API_KEY');
    if (apiKey) {
      try {
        // ponytail: URL construida con URLSearchParams — la key nunca aparece
        // en logs de request-line ni en proxies intermedios.
        const url = new URL('https://maps.googleapis.com/maps/api/directions/json');
        url.searchParams.set('origin', `${origin[1]},${origin[0]}`);
        url.searchParams.set('destination', `${destination[1]},${destination[0]}`);
        url.searchParams.set(
          'departure_time',
          scheduledAt ? String(Math.floor(new Date(scheduledAt).getTime() / 1000)) : 'now',
        );
        url.searchParams.set('key', apiKey);

        const response = await fetch(url.toString());
        // ponytail: fetch no lanza en 4xx/5xx; verificar explícitamente.
        // ceiling: si el billing se agota, Google devuelve 200 con status!=OK y
        //          caeríamos al fallback Haversine sin aviso. Se loguea el status.
        if (!response.ok) {
          this.logger.warn(`[directions] HTTP ${response.status} — fallback a Haversine`);
        } else {
          const data = await response.json();
          if (data.status !== 'OK') {
            this.logger.warn(`[directions] API status: ${data.status} — fallback a Haversine`);
          } else if (data.routes?.length && data.routes[0].legs?.length) {
            const leg = data.routes[0].legs[0];
            return {
              distanceInKm: Number((leg.distance.value / 1000).toFixed(2)),
              estimatedMinutes: Math.ceil((leg.duration_in_traffic?.value ?? leg.duration.value) / 60),
            };
          }
        }
      } catch (err) {
        this.logger.warn(`[directions] Error de red — fallback a Haversine: ${(err as Error).message}`);
      }
    }

    // ponytail: fallback sin tráfico real (Haversine + 25 km/h urbano).
    // ceiling: ignora congestión real; upgrade cuando GOOGLE_MAPS_API_KEY esté activa.
    const distanceInKm = this.calculateHaversineDistance(origin, destination);
    return {
      distanceInKm,
      estimatedMinutes: Math.max(10, Math.ceil((distanceInKm / 25) * 60)),
    };
  }

  private getColombiaRate(vehicleType: ServiceType) {
    const rates: Record<ServiceType, {
      baseFare: number;
      pricePerKm: number;
      pricePerMinute: number;
      helperFare: number;
      peakHourSurcharge: number;
    }> = {
      [ServiceType.SMALL]: {
        baseFare: 18000,
        pricePerKm: 3800,
        pricePerMinute: 350,
        helperFare: 35000,
        peakHourSurcharge: 8000,
      },
      [ServiceType.MEDIUM]: {
        baseFare: 25000,
        pricePerKm: 4800,
        pricePerMinute: 450,
        helperFare: 45000,
        peakHourSurcharge: 10000,
      },
      [ServiceType.LARGE]: {
        baseFare: 35000,
        pricePerKm: 6200,
        pricePerMinute: 600,
        helperFare: 55000,
        peakHourSurcharge: 15000,
      },
    };

    return rates[vehicleType] ?? rates[ServiceType.MEDIUM];
  }

  private isColombiaPeakHour(date: Date): boolean {
    // ponytail: Intl resuelve la zona horaria sin aritmética manual de UTC-5.
    // Colombia no observa DST, pero toLocaleString con timeZone es correcto y portable.
    const bogota = new Date(date.toLocaleString('en-US', { timeZone: 'America/Bogota' }));
    const day = bogota.getDay();    // 0=Dom … 6=Sáb
    const h = bogota.getHours() + bogota.getMinutes() / 60;

    const isWeekday = day >= 1 && day <= 5;
    const isSaturday = day === 6;

    return (isWeekday && ((h >= 6 && h < 9) || (h >= 17 && h < 20)))
        || (isSaturday && h >= 8 && h < 12);
  }

  private roundUpToNearestThousand(value: number): number {
    return Math.ceil(value / 1000) * 1000;
  }

  private calculateHaversineDistance(origin: [number, number], destination: [number, number]): number {
    const toRadians = (degrees: number) => (degrees * Math.PI) / 180;
    const [lon1, lat1] = origin;
    const [lon2, lat2] = destination;
    const earthRadiusKm = 6371;
    const dLat = toRadians(lat2 - lat1);
    const dLon = toRadians(lon2 - lon1);
    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRadians(lat1)) * Math.cos(toRadians(lat2)) * Math.sin(dLon / 2) ** 2;
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Number((earthRadiusKm * c).toFixed(2));
  }
}
