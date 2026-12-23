import {
  BadRequestException,
  ConflictException,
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
  DocumentKind,
  DocumentProblem,
  DriverCancelReason,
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
import { ChangeVehicleDto } from '../users/dto/change-vehicle.dto';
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

/** A driver is on a trip, and therefore not available, while a service is in one of these. */
const ACTIVE_TRIP_STATUSES: ServiceStatus[] = [
  ServiceStatus.DRIVER_ASSIGNED,
  ServiceStatus.DRIVER_ACCEPTED,
  ServiceStatus.DRIVER_ARRIVED,
  ServiceStatus.LOADING,
  ServiceStatus.IN_TRANSIT,
  ServiceStatus.UNLOADING,
];

/** Before loading, another driver can still take over. */
const DRIVER_CANCELLABLE_STATUSES: ServiceStatus[] = [
  ServiceStatus.DRIVER_ASSIGNED,
  ServiceStatus.DRIVER_ACCEPTED,
  ServiceStatus.DRIVER_ARRIVED,
];

/** Another driver would find the same problem. */
const TRIP_ENDING_REASONS = [DriverCancelReason.CLIENT_NO_SHOW, DriverCancelReason.NOT_AS_DESCRIBED];

/** The driver cannot take other trips either. */
const UNFIT_REASONS = [DriverCancelReason.VEHICLE_PROBLEM, DriverCancelReason.PERSONAL_PROBLEM];

/**
 * What each helper is paid for every floor climbed on foot. With the helper fare it averages
 * 80.000 COP for one helper and a third floor.
 */
const STAIRS_FARE_PER_FLOOR = 17500;

const MINUTE_MS = 60_000;
const HOUR_MS = 60 * MINUTE_MS;

/** Rules for moves requested for a later date. */
const SCHEDULING = {
  minNoticeMs: 2 * HOUR_MS,
  maxNoticeMs: 60 * 24 * HOUR_MS,
  /** Two bookings of one driver must be at least this far apart. */
  bookingGapMs: 4 * HOUR_MS,
  /** The driver may set off, and stops getting immediate offers, this long before. */
  startWindowMs: 3 * HOUR_MS,
  /** Without a booking, the normal search starts this long before and repeats. */
  searchLeadMs: 45 * MINUTE_MS,
  searchRetryMs: 5 * MINUTE_MS,
  /** Past the agreed time by this much, the search is given up. */
  searchGraceMs: 30 * MINUTE_MS,
  /** A driver who has not set off this long after the agreed time loses the booking. */
  noShowMs: 10 * MINUTE_MS,
  /** Booking reveals the client's details, so it cannot be undone at will. */
  maxReturnsPerDay: 3,
};

/** Ended without anybody to do it: the client may ask again. */
const NOT_FOUND_STATUSES: ServiceStatus[] = [ServiceStatus.NO_DRIVERS_AVAILABLE, ServiceStatus.CANCELED_BY_TIMEOUT];

/** The price is kept when asking again, so not for long. */
const RETRY_WINDOW_MS = 24 * HOUR_MS;

/** Accepted trips a driver may leave in a day. After that, no requests until some time passes. */
const MAX_TRIPS_LEFT_PER_DAY = 3;

const fromNow = (ms: number): Date => new Date(Date.now() + ms);

/** Main street at the start of an address, up to its own number: "Cl. 45A Sur". */
const MAIN_STREET =
  /^(?:(?:avenida|av\.?)\s+)?(?:calle|cll?\.?|carrera|cra\.?|cr\.?|kr\.?|ak\.?|ac\.?|diagonal|dg\.?|transversal|tv\.?|transv\.?)\s*\d{1,3}(?:\s?[a-z])?(?:\s+bis)?(?:\s+(?:sur|norte|este|oeste))?(?![\p{L}\d])/iu;

/** Localities of Bogota and nearby towns. */
const KNOWN_AREAS = new Set([
  'usaquen', 'chapinero', 'santa fe', 'san cristobal', 'usme', 'tunjuelito', 'bosa', 'kennedy', 'fontibon',
  'engativa', 'suba', 'barrios unidos', 'teusaquillo', 'los martires', 'antonio narino', 'puente aranda',
  'la candelaria', 'rafael uribe uribe', 'ciudad bolivar', 'sumapaz', 'bogota', 'bogota dc',
  'soacha', 'chia', 'cajica', 'cota', 'funza', 'mosquera', 'madrid', 'la calera', 'zipaquira', 'facatativa',
]);

/**
 * "Calle 45 # 13-20, Chapinero" becomes "Calle 45, Chapinero": enough to decide, not to find the home.
 * It keeps only what it recognizes, because addresses are written in too many ways to strip the rest.
 */
const areaOf = (address: string): string => {
  const parts = address.split(',').map((part) => part.trim());
  const street = parts[0].match(MAIN_STREET)?.[0].trim();
  const areas = parts.filter((part) =>
    KNOWN_AREAS.has(part.normalize('NFD').replace(/[\u0300-\u036f.]/g, '').toLowerCase()),
  );
  return [street, ...areas].filter(Boolean).join(', ') || 'Bogotá y alrededores';
};

/** From LOADING on, the client's things are in the truck: ending the trip is up to the driver. */
const CLIENT_CANCELLABLE_STATUSES: ServiceStatus[] = Object.values(ServiceStatus).filter((status) =>
  [
    ServiceStatus.SCHEDULED,
    ServiceStatus.BOOKED,
    ServiceStatus.CREATED,
    ServiceStatus.SEARCHING_DRIVER,
    ServiceStatus.DRIVER_ASSIGNED,
    ServiceStatus.DRIVER_ACCEPTED,
    ServiceStatus.DRIVER_ARRIVED,
  ].includes(normalizeServiceStatus(status)),
);

@Injectable()
export class ServicesService implements OnModuleInit {
  private readonly logger = new Logger(ServicesService.name);
  private readonly assignmentRadiiMeters = [3000, 6000, 12000];
  private readonly assignmentBatchSize = 3;
  private readonly batchTimeoutMs = 15000;
  private readonly maxAssignmentMs = 55000;
  /** Longer than any accept request takes; past it, an unfinished reservation counts as abandoned. */
  private readonly reservationMs = 30000;
  /** Searches running in this process, with the service as it was when each one started. */
  private readonly runningSearches = new Map<string, Promise<Service>[]>();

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
    // Best effort: a database hiccup at boot must not prevent startup, the cron retries.
    try {
      await this.reconcileStaleSearches();
    } catch (err) {
      this.logger.warn(`[reconcile] skipped at startup: ${(err as Error).message}`);
    }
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

  // Scheduled moves nobody booked get the normal search as their time approaches.
  @Cron(CronExpression.EVERY_MINUTE)
  async launchDueSearches(): Promise<void> {
    const noShows = await this.serviceModel.find({
      status: ServiceStatus.BOOKED,
      scheduledAt: { $lt: fromNow(-SCHEDULING.noShowMs) },
    }).select('_id driverId').lean();
    for (const { _id, driverId } of noShows) {
      this.logger.warn(`[scheduled] driver ${driverId} did not set off for ${_id}`);
      await this.releaseBooking(String(_id), driverId!, true).catch((err: Error) =>
        this.logger.error(`[scheduled] booking ${_id} not released: ${err.message}`));
    }

    const due = await this.serviceModel.find({
      status: ServiceStatus.SCHEDULED,
      scheduledAt: { $lte: fromNow(SCHEDULING.searchLeadMs) },
      $or: [
        { nextSearchAt: null },
        { nextSearchAt: { $lte: new Date() } },
        { scheduledAt: { $lt: fromNow(-SCHEDULING.searchGraceMs) } },
      ],
    }).select('_id scheduledAt').lean();

    for (const { _id, scheduledAt } of due) {
      const id = String(_id);
      try {
        if (scheduledAt!.getTime() < Date.now() - SCHEDULING.searchGraceMs) {
          await this.giveUpScheduled(id);
        } else {
          await this.launchSearch(id, { status: ServiceStatus.SCHEDULED });
        }
      } catch (err) {
        // The others must still be searched; this one is tried again on the next run.
        this.logger.error(`[scheduled] search for ${id} not started: ${(err as Error).message}`);
      }
    }
  }

  private async giveUpScheduled(serviceId: string): Promise<void> {
    const status = ServiceStatus.NO_DRIVERS_AVAILABLE;
    const { modifiedCount } = await this.serviceModel.updateOne(
      { _id: serviceId, status: ServiceStatus.SCHEDULED },
      { $set: { status } },
    );
    if (modifiedCount) {
      this.servicesGateway.broadcastNoDriversAvailable(serviceId, { serviceId, status });
    }
  }

  async create(userId: string, createServiceDto: CreateServiceDto): Promise<Service> {
    const { scheduledAt } = createServiceDto;
    if (scheduledAt) this.assertNotice(scheduledAt);
    // The client's totalPrice is never trusted; the fare is always computed here.
    const { estimatedPrice, distanceInKm, estimatedMinutes } = await this.quote({
      origin: createServiceDto.origin,
      destination: createServiceDto.destination,
      vehicleType: createServiceDto.vehicleType,
      helpersCount: createServiceDto.helpersCount ?? 0,
      floorOrigin: createServiceDto.inventory.floorOrigin,
      floorDestination: createServiceDto.inventory.floorDestination,
      elevatorOrigin: createServiceDto.inventory.elevatorOrigin,
      elevatorDestination: createServiceDto.inventory.elevatorDestination,
      scheduledAt,
    });
    const created = await this.serviceModel.create({
      ...createServiceDto,
      totalPrice: estimatedPrice,
      distanceInKm,
      estimatedMinutes,
      userId,
      status: scheduledAt ? ServiceStatus.SCHEDULED : ServiceStatus.CREATED,
    });
    // Checked after saving: a deletion that started before did not see this trip.
    try {
      if (await this.userModel.exists({ _id: userId, deletedAt: { $ne: null } })) {
        throw new ForbiddenException('Tu cuenta ya no existe');
      }
    } catch (err) {
      await this.serviceModel.deleteOne({ _id: created._id });
      throw err;
    }
    return created;
  }

  private assertNotice(scheduledAt: string): void {
    const notice = new Date(scheduledAt).getTime() - Date.now();
    // Written so that an unreadable date (NaN) is rejected too.
    if (!(notice >= SCHEDULING.minNoticeMs && notice <= SCHEDULING.maxNoticeMs)) {
      throw new BadRequestException('Programa el trasteo entre 2 horas y 60 días después de este momento');
    }
  }

  /** Nobody took it: looks again right away, or leaves it open for another date. */
  async retrySearch(id: string, actor: AuthenticatedUser, scheduledAt?: string): Promise<Service> {
    const service = await this.findOne(id);
    if (!isServiceOwner(actor, service)) {
      throw new ForbiddenException('Only the client who requested this service can search again');
    }
    if (scheduledAt) this.assertNotice(scheduledAt);
    const expected = {
      status: { $in: NOT_FOUND_STATUSES }, updatedAt: { $gt: fromNow(-RETRY_WINDOW_MS) },
    };
    if (scheduledAt) {
      const scheduled = await this.serviceModel.findOneAndUpdate(
        { _id: id, ...expected },
        { $set: { status: ServiceStatus.SCHEDULED, scheduledAt }, $unset: { nextSearchAt: 1, assignment: 1 } },
        { new: true },
      ).exec();
      if (scheduled) {
        this.servicesGateway.broadcastServiceUpdate(id, { serviceId: id, status: ServiceStatus.SCHEDULED });
        return scheduled;
      }
    } else {
      const searching = await this.launchSearch(id, expected, { $unset: { scheduledAt: 1, nextSearchAt: 1 } });
      if (searching) return searching;
    }
    // Asked twice, the first one already did it.
    const current = await this.findOne(id);
    const wanted = scheduledAt ? ServiceStatus.SCHEDULED : ServiceStatus.SEARCHING_DRIVER;
    if (current.status === wanted) return current;
    throw new ConflictException(
      NOT_FOUND_STATUSES.includes(normalizeServiceStatus(current.status))
        ? 'Pasó más de un día y el precio pudo cambiar. Solicita el trasteo de nuevo'
        : 'Este trasteo ya no está buscando conductor',
    );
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
    const stairsFloors =
      this.floorsOnFoot(quoteServiceDto.floorOrigin, quoteServiceDto.elevatorOrigin) +
      this.floorsOnFoot(quoteServiceDto.floorDestination, quoteServiceDto.elevatorDestination);
    const stairsSurcharge = stairsFloors * helpersCount * STAIRS_FARE_PER_FLOOR;

    const rawPrice =
      rate.baseFare +
      routeMetrics.distanceInKm * rate.pricePerKm +
      routeMetrics.estimatedMinutes * rate.pricePerMinute +
      helpersCount * rate.helperFare +
      stairsSurcharge +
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
      stairsFloors,
      stairsFarePerFloor: STAIRS_FARE_PER_FLOOR,
      stairsSurcharge,
      estimatedPrice: this.roundUpToNearestThousand(rawPrice),
      currency: 'COP',
    };
  }

  /** Floors climbed by stairs at one end of the trip. The first floor is at street level. */
  private floorsOnFoot(floor?: number, hasElevator?: boolean): number {
    return hasElevator ? 0 : Math.max(0, (floor ?? 1) - 1);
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

  /**
   * Service plus contact data, for the tracking screen: the client sees their driver, and the
   * driver sees the client while the trip is booked or active.
   */
  async getServiceDetails(id: string, actor: AuthenticatedUser) {
    const service = await this.findOneForUser(id, actor);
    const driver = service.driverId ? await this.getDriverSummary(service.driverId) : null;
    const showsClient = !isServiceOwner(actor, service)
      && (isAdmin(actor)
        || [...ACTIVE_TRIP_STATUSES, ServiceStatus.BOOKED].includes(normalizeServiceStatus(service.status)));
    const client = showsClient ? await this.getClientContact(service.userId) : undefined;
    return { ...service.toObject(), driver, ...(client ? { client } : {}) };
  }

  /** Cancels a trip at the request of its client, whatever stage before loading it is in. */
  async cancelByClient(id: string, actor: AuthenticatedUser): Promise<Service> {
    const service = await this.findOne(id);
    if (!isServiceOwner(actor, service)) {
      throw new ForbiddenException('Only the client who requested this service can cancel it');
    }

    // Filters on every cancellable status at once: a driver accepting or arriving at the same
    // moment does not make it fail, and the result tells which driver has to be freed.
    // Returns the service as it was, to know whether its driver was already busy with it.
    const previous = await this.serviceModel.findOneAndUpdate(
      { _id: id, status: { $in: CLIENT_CANCELLABLE_STATUSES } },
      {
        $set: { status: ServiceStatus.CANCELLED, cancelledBy: actor.role, cancelledAt: new Date() },
        $unset: { 'assignment.activeOfferBatchId': '' },
      },
    ).exec();
    if (!previous) {
      const current = await this.findOne(id);
      const status = normalizeServiceStatus(current.status);
      if (status === ServiceStatus.CANCELLED) {
        // Repairs a release that failed the first time, without touching a newer trip.
        if (current.driverId && current.cancelledAt && !(await this.hasActiveTrip(current.driverId))) {
          await this.releaseDriver(current.driverId, current.cancelledAt);
        }
        return current;
      }
      throw new ConflictException(
        ACTIVE_TRIP_STATUSES.includes(status)
          ? 'La carga ya empezó. Habla con tu conductor para detener el trasteo.'
          : 'Este trasteo ya terminó.',
      );
    }

    const { driverId } = previous;
    if (driverId && ACTIVE_TRIP_STATUSES.includes(normalizeServiceStatus(previous.status))) {
      await this.releaseDriver(driverId);
    }
    this.servicesGateway.broadcastCancelledByClient(id, driverId, {
      serviceId: id,
      status: ServiceStatus.CANCELLED,
      driverId,
      event: 'cancelledByClient',
    });
    if (!driverId) {
      this.withdrawOffers(previous);
    }
    return this.findOne(id);
  }

  /** The driver leaves a trip before loading. Usually someone else takes it; some reasons end it. */
  async cancelByDriver(id: string, actor: AuthenticatedUser, reason: DriverCancelReason) {
    const service = await this.findOne(id);
    const driverId = actor.userId;
    if (await this.hasLeftTrip(id, driverId)) {
      return { serviceId: id, status: service.status };
    }
    if (!isAssignedDriver(actor, service)) {
      throw new ForbiddenException('Ya no tienes este viaje');
    }
    if (reason === DriverCancelReason.CLIENT_NO_SHOW && service.status !== ServiceStatus.DRIVER_ARRIVED) {
      throw new ConflictException('Primero marca que llegaste al punto de recogida');
    }

    const mine = { driverId, status: { $in: DRIVER_CANCELLABLE_STATUSES } };
    const endsTrip = TRIP_ENDING_REASONS.includes(reason);
    const changed = endsTrip
      ? await this.serviceModel.findOneAndUpdate(
        { _id: id, ...mine },
        { $set: { status: ServiceStatus.CANCELLED, cancelledBy: actor.role, cancelledAt: new Date(), cancelReason: reason } },
        { new: true },
      ).exec()
      : await this.replaceDriver(service, mine, { driverId, at: new Date(), reason });
    if (!changed) {
      if (await this.hasLeftTrip(id, driverId)) {
        return { serviceId: id, status: (await this.findOne(id)).status };
      }
      throw new ConflictException('La carga ya empezó o el viaje ya terminó');
    }

    if (UNFIT_REASONS.includes(reason)) {
      await this.takeOffline(driverId);
    } else {
      await this.releaseDriver(driverId);
    }
    if (endsTrip) {
      this.servicesGateway.broadcastServiceUpdate(id, {
        serviceId: id,
        status: ServiceStatus.CANCELLED,
        driverId,
        event: 'cancelledByDriver',
      });
    }
    return { serviceId: id, status: changed.status };
  }

  /** Whether this driver already cancelled the trip: they may repeat the request after losing its reply. */
  private async hasLeftTrip(id: string, driverId: string): Promise<boolean> {
    return !!(await this.serviceModel.exists({
      _id: id,
      $or: [
        { driverId, status: ServiceStatus.CANCELLED, cancelReason: { $ne: null } },
        // An admin may have given it back to them since: then it is theirs to cancel again.
        { driverId: { $ne: driverId }, bookingReturns: { $elemMatch: { driverId, reason: { $ne: null } } } },
      ],
    }));
  }

  /** Opens the trip to others: back to the list if it is still early, a new search otherwise. */
  private async replaceDriver(
    service: Service,
    expected: Record<string, unknown>,
    bookingReturn: { driverId: string; at: Date; reason: DriverCancelReason },
  ): Promise<Service | null> {
    const id = String(service._id);
    const changes = { $unset: { driverId: 1, acceptedAt: 1 }, $push: { bookingReturns: bookingReturn } };
    if (!service.scheduledAt || service.scheduledAt <= fromNow(SCHEDULING.searchLeadMs)) {
      return this.launchSearch(id, expected, changes, () => {
        // Closed before the new search offers it again to the same drivers.
        this.withdrawOffers(service);
        this.announceDriverLeft(id, bookingReturn.driverId, ServiceStatus.SEARCHING_DRIVER);
      });
    }
    const reopened = await this.serviceModel.findOneAndUpdate(
      { _id: id, ...expected },
      { ...changes, $set: { status: ServiceStatus.SCHEDULED } },
      { new: true },
    ).exec();
    if (reopened) {
      this.announceDriverLeft(id, bookingReturn.driverId, ServiceStatus.SCHEDULED);
    }
    return reopened;
  }

  private announceDriverLeft(serviceId: string, driverId: string, status: ServiceStatus): void {
    this.servicesGateway.removeDriverFromService(serviceId, driverId);
    this.servicesGateway.broadcastServiceUpdate(serviceId, { serviceId, status, event: 'driverCancelled' });
  }

  /** The client pays the driver directly; this only records that it happened. */
  async confirmPayment(id: string, actor: AuthenticatedUser) {
    const service = await this.findOne(id);
    if (!isAssignedDriver(actor, service)) {
      throw new ForbiddenException('Solo el conductor de este viaje puede confirmar el pago');
    }
    if (normalizeServiceStatus(service.status) !== ServiceStatus.COMPLETED) {
      throw new ConflictException('Podrás confirmar el pago cuando termine el trasteo');
    }
    const { modifiedCount } = await this.serviceModel.updateOne(
      { _id: id, paidAt: null },
      { $set: { paidAt: new Date() } },
    );
    if (modifiedCount) {
      this.servicesGateway.broadcastServiceUpdate(id, {
        serviceId: id,
        status: ServiceStatus.COMPLETED,
        event: 'paymentReceived',
      });
    }
    return { serviceId: id, paid: true };
  }

  /** Scheduled moves this driver could book. Says nothing that identifies the client or their home. */
  async findOpenForDriver(driverId: string) {
    const vehicleType = await this.approvedVehicleType(driverId);
    const services = await this.serviceModel.find({
      status: ServiceStatus.SCHEDULED,
      scheduledAt: { $gt: new Date() },
      'bookingReturns.driverId': { $ne: driverId },
      vehicleType: {
        $in: Object.values(ServiceType).filter((type) => this.getCompatibleDriverVehicleTypes(type).includes(vehicleType)),
      },
    }).sort({ scheduledAt: 1 }).limit(50).exec();

    return services.map((service) => ({
      serviceId: String(service._id),
      scheduledAt: service.scheduledAt,
      originArea: areaOf(service.originAddress),
      destinationArea: areaOf(service.destinationAddress),
      vehicleType: service.vehicleType,
      totalPrice: service.totalPrice,
      distanceInKm: service.distanceInKm,
      estimatedMinutes: service.estimatedMinutes,
      paymentMethod: service.paymentMethod,
      helpersCount: service.helpersCount,
      inventorySummary: this.summarizeInventory(service),
    }));
  }

  /** Commits a driver to a scheduled move. They stay on the market until they set off. */
  async bookScheduled(id: string, driverId: string): Promise<Service> {
    const vehicleType = await this.approvedVehicleType(driverId);
    const service = await this.findOne(id);
    if (!this.getCompatibleDriverVehicleTypes(service.vehicleType).includes(vehicleType)) {
      throw new ForbiddenException('Tu vehículo no es adecuado para este trasteo');
    }
    const recentReturns = await this.serviceModel.countDocuments({
      bookingReturns: { $elemMatch: { driverId, at: { $gt: fromNow(-24 * HOUR_MS) } } },
    });
    if (recentReturns >= SCHEDULING.maxReturnsPerDay) {
      throw new ConflictException('Dejaste varios trasteos reservados sin hacer. Podrás reservar de nuevo mañana');
    }

    const booked = await this.serviceModel.findOneAndUpdate(
      {
        _id: id,
        status: ServiceStatus.SCHEDULED,
        scheduledAt: { $gt: new Date() },
        'bookingReturns.driverId': { $ne: driverId },
      },
      { $set: { status: ServiceStatus.BOOKED, driverId } },
      { new: true },
    ).exec();
    if (!booked) {
      // A repeated request, for example because the first reply was lost.
      const current = await this.findOne(id);
      if (current.status === ServiceStatus.BOOKED && current.driverId === driverId) {
        return current;
      }
      throw new ConflictException('Este trasteo ya no está disponible');
    }

    // Checked after taking it: of two simultaneous bookings, at least one sees the other.
    const at = booked.scheduledAt!.getTime();
    const overlaps = await this.serviceModel.exists({
      _id: { $ne: booked._id },
      driverId,
      status: { $in: [ServiceStatus.BOOKED, ...ACTIVE_TRIP_STATUSES] },
      scheduledAt: {
        $gt: new Date(at - SCHEDULING.bookingGapMs),
        $lt: new Date(at + SCHEDULING.bookingGapMs),
      },
    }).catch(async (err) => {
      await this.returnToOpenList(id, driverId);
      throw err;
    });
    if (overlaps) {
      await this.returnToOpenList(id, driverId);
      throw new ConflictException('Ya reservaste otro trasteo a una hora cercana');
    }
    // An account deleted or no longer approved since the first check gave back its bookings without this one.
    await this.approvedVehicleType(driverId).catch(async (err) => {
      await this.returnToOpenList(id, driverId);
      throw err;
    });

    this.servicesGateway.broadcastServiceUpdate(id, { serviceId: id, status: ServiceStatus.BOOKED, driverId });
    this.servicesGateway.broadcastDriverAssigned(id, {
      serviceId: id,
      driver: await this.getDriverSummary(driverId),
    });
    return booked;
  }

  /** The driver cannot make it: the move is open again for others. */
  async giveBackBooking(id: string, driverId: string): Promise<{ serviceId: string; status: ServiceStatus }> {
    await this.findOne(id);
    if (!(await this.releaseBooking(id, driverId, true))) {
      throw new ConflictException('Este trasteo no está reservado por ti o ya empezó');
    }
    return { serviceId: id, status: ServiceStatus.SCHEDULED };
  }

  /** Opens a booked move to others and tells the client. False if the driver no longer had it. */
  private async releaseBooking(id: string, driverId: string, driverFailed: boolean): Promise<boolean> {
    if (!(await this.returnToOpenList(id, driverId, driverFailed))) {
      return false;
    }
    this.servicesGateway.removeDriverFromService(id, driverId);
    this.servicesGateway.broadcastServiceUpdate(id, {
      serviceId: id,
      status: ServiceStatus.SCHEDULED,
      event: 'bookingReturned',
    });
    return true;
  }

  private async returnToOpenList(id: string, driverId: string, driverFailed = false): Promise<boolean> {
    const { modifiedCount } = await this.serviceModel.updateOne(
      { _id: id, driverId, status: ServiceStatus.BOOKED },
      {
        $set: { status: ServiceStatus.SCHEDULED },
        $unset: { driverId: 1 },
        ...(driverFailed ? { $push: { bookingReturns: { driverId, at: new Date() } } } : {}),
      },
    );
    return modifiedCount > 0;
  }

  /** The driver of a booking sets off: from here on it is a trip like any other. */
  private async startBooked(service: Service, driverId: string): Promise<Service> {
    const id = String(service._id);
    if (service.scheduledAt && service.scheduledAt > fromNow(SCHEDULING.startWindowMs)) {
      throw new ConflictException('Podrás empezar desde 3 horas antes de la hora acordada');
    }
    if (await this.hasActiveTrip(driverId)) {
      throw new ConflictException('Termina tu viaje activo antes de empezar este');
    }
    // Whoever left too many trips cannot be available, but still has to do what they booked.
    if (!(await this.reserveDriver(driverId, await this.hasLeftTooMany(driverId)))) {
      throw new ConflictException('Actívate como disponible en Inicio para empezar el viaje');
    }

    const started = await this.claim(
      id,
      driverId,
      { status: ServiceStatus.BOOKED, driverId },
      { status: ServiceStatus.DRIVER_ACCEPTED, acceptedAt: new Date() },
    );
    if (!started) {
      throw new ConflictException('El trasteo cambió. Actualiza e intenta de nuevo');
    }
    this.servicesGateway.broadcastDriverAccepted(id, { serviceId: id, status: started.status, driverId });
    return started;
  }

  private async hasActiveTrip(driverId: string): Promise<boolean> {
    return !!(await this.serviceModel.exists({ driverId, status: { $in: ACTIVE_TRIP_STATUSES } }));
  }

  private async approvedVehicleType(driverId: string): Promise<DriverVehicleType> {
    const driver = await this.userModel.findById(driverId).select('isApproved isActiveDriver vehicleType').lean().exec();
    if (!driver?.isApproved || !driver.isActiveDriver) {
      throw new ForbiddenException('Tu cuenta de conductor está pendiente de aprobación');
    }
    return driver.vehicleType as DriverVehicleType;
  }

  private summarizeInventory({ inventory }: Service) {
    return {
      rooms: inventory?.rooms,
      boxesEstimated: inventory?.boxesEstimated,
      largeItemsCount: inventory?.largeItems?.length ?? 0,
      largeItems: (inventory?.largeItems ?? []).map(({ type, quantity }) => ({ type, quantity })),
      floorOrigin: inventory?.floorOrigin,
      floorDestination: inventory?.floorDestination,
      elevatorOrigin: inventory?.elevatorOrigin ?? false,
      elevatorDestination: inventory?.elevatorDestination ?? false,
      hasFragileItems: inventory?.hasFragileItems,
    };
  }

  /** Closes the offer on the screen of every driver who may still be looking at it. */
  private withdrawOffers(service: Service): void {
    const { offeredDriverIds = [], rejectedDriverIds = [], expiredDriverIds = [] } = service.assignment ?? {};
    for (const driverId of offeredDriverIds) {
      if (rejectedDriverIds.includes(driverId) || expiredDriverIds.includes(driverId)) continue;
      this.servicesGateway.broadcastDriverOfferTaken(driverId, {
        serviceId: String(service._id),
        status: ServiceStatus.CANCELLED,
      });
    }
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
      if (currentStatus === ServiceStatus.BOOKED) {
        if (nextStatus === ServiceStatus.DRIVER_ACCEPTED) {
          return this.startBooked(service, actor.userId);
        }
        // Cancelling is up to the client; a driver who cannot make it gives the booking back.
        throw new ForbiddenException('Devuelve la reserva si no puedes hacer este trasteo');
      }
      // The only assignment step a driver owns: confirming a trip an admin gave them.
      const confirmsAssignment =
        currentStatus === ServiceStatus.DRIVER_ASSIGNED && nextStatus === ServiceStatus.DRIVER_ACCEPTED;
      if (!confirmsAssignment && !DRIVER_SETTABLE_STATUSES.includes(nextStatus)) {
        throw new ForbiddenException(`Drivers cannot set status ${nextStatus}`);
      }
    }

    this.validateStatusTransition(currentStatus, nextStatus);

    if (nextStatus === ServiceStatus.DRIVER_ASSIGNED && !updateServiceStatusDto.driverId) {
      throw new BadRequestException('driverId is required when assigning a driver');
    }

    // Conditional on the status we validated, so concurrent updates cannot skip a transition.
    const updatedService = await this.serviceModel.findOneAndUpdate(
      { _id: id, status: service.status },
      {
        $set: {
          status: nextStatus,
          ...(nextStatus === ServiceStatus.DRIVER_ACCEPTED ? { acceptedAt: new Date() } : {}),
          ...(nextStatus === ServiceStatus.COMPLETED && currentStatus !== nextStatus ? { completedAt: new Date() } : {}),
          ...(nextStatus === ServiceStatus.CANCELLED && currentStatus !== nextStatus
            ? { cancelledBy: actor.role, cancelledAt: new Date() }
            : {}),
          ...(updateServiceStatusDto.driverId ? { driverId: updateServiceStatusDto.driverId } : {}),
        },
      },
      { new: true },
    ).exec();
    if (!updatedService) {
      throw new ConflictException('The service changed in the meantime, refresh and try again');
    }

    const tripEnded = [ServiceStatus.COMPLETED, ServiceStatus.CANCELLED].includes(nextStatus);
    if (tripEnded && ACTIVE_TRIP_STATUSES.includes(currentStatus) && updatedService.driverId) {
      await this.releaseDriver(updatedService.driverId);
    }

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

    if (!Types.ObjectId.isValid(driverId) || !(await this.reserveDriver(driverId))) {
      throw new NotFoundException(`Driver with id ${driverId} not found or not available`);
    }

    const updatedService = await this.claimService(serviceId, driverId, ServiceStatus.DRIVER_ASSIGNED);
    if (!updatedService) {
      throw new ConflictException('The service was taken by another driver');
    }

    this.servicesGateway.broadcastDriverAssigned(serviceId, {
      serviceId,
      driver: await this.getDriverSummary(driverId),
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

    // A second cascade would offer the trip twice. One left over from a restart is started again.
    const running = this.runningSearches.get(serviceId)?.at(-1);
    if (running) {
      return running;
    }
    // Null if it was cancelled or assigned in the meantime: there is nothing to search for.
    return (await this.launchSearch(serviceId, { status: service.status })) ?? this.findOne(serviceId);
  }

  /**
   * Starts a search if the service is still as `expected`, applying `changes` in the same write.
   * `onStarted` runs after that write and before any driver is offered the trip.
   */
  private async launchSearch(
    serviceId: string,
    expected: Record<string, unknown>,
    changes: Record<string, unknown> = {},
    onStarted?: () => void,
  ): Promise<Service | null> {
    const startedAt = new Date();
    const assignment = {
      strategy: 'BATCH_NEAREST',
      batchSize: this.assignmentBatchSize,
      batchTimeoutSeconds: this.batchTimeoutMs / 1000,
      maxSearchSeconds: this.maxAssignmentMs / 1000,
      currentBatch: 0,
      currentRadiusMeters: 0,
      offeredDriverIds: [],
      rejectedDriverIds: [],
      expiredDriverIds: [],
      startedAt,
      expiresAt: new Date(startedAt.getTime() + this.maxAssignmentMs),
    };

    // Registered before the write, so that a repeated request joins this search.
    const search = this.serviceModel.findOneAndUpdate(
      { _id: serviceId, ...expected },
      { ...changes, $set: { status: ServiceStatus.SEARCHING_DRIVER, assignment } },
      { new: true },
    ).exec();
    const running = search.then((service) => service ?? this.findOne(serviceId));
    running.catch(() => undefined);
    this.runningSearches.set(serviceId, [...(this.runningSearches.get(serviceId) ?? []), running]);
    // Another search of the same service may be under way: only this one is removed.
    const finish = () => {
      const others = (this.runningSearches.get(serviceId) ?? []).filter((other) => other !== running);
      if (others.length) this.runningSearches.set(serviceId, others);
      else this.runningSearches.delete(serviceId);
    };

    let updatedService: Service | null;
    try {
      updatedService = await search;
    } catch (err) {
      finish();
      throw err;
    }
    if (!updatedService) {
      finish();
      return null;
    }
    // The searches it replaces stop on their own.
    this.runningSearches.set(serviceId, [running]);
    onStarted?.();
    this.servicesGateway.broadcastServiceUpdate(serviceId, {
      serviceId,
      status: ServiceStatus.SEARCHING_DRIVER,
      event: 'service:searchingStarted',
    });

    // Runs in the background: an unhandled rejection here would take the whole process down.
    // If it fails, the reconciliation cron closes the search once it expires.
    this.runAssignmentCascade(serviceId, startedAt)
      .catch((err) =>
        this.logger.error(`[assignment] cascade failed for ${serviceId}: ${(err as Error).message}`),
      )
      .finally(finish);
    return updatedService;
  }

  async driverResponse(serviceId: string, driverId: string, accept: boolean): Promise<Service> {
    const service = await this.findOne(serviceId);
    const currentStatus = normalizeServiceStatus(service.status as ServiceStatus);

    if (currentStatus !== ServiceStatus.SEARCHING_DRIVER) {
      throw new BadRequestException('La oferta ya no está disponible');
    }

    if (!accept) {
      const { matchedCount } = await this.serviceModel.updateOne(
        { _id: serviceId, 'assignment.offeredDriverIds': driverId },
        { $addToSet: { 'assignment.rejectedDriverIds': driverId } },
      );
      if (!matchedCount) {
        throw new ForbiddenException('This service was not offered to you');
      }
      this.servicesGateway.broadcastServiceUpdate(serviceId, {
        serviceId,
        status: ServiceStatus.SEARCHING_DRIVER,
        event: 'driverDeclined',
        driverId,
      });
      return service;
    }

    if (!service.assignment?.offeredDriverIds?.includes(driverId)) {
      throw new ForbiddenException('This service was not offered to you');
    }

    // Reserve the driver first: it stops one driver from accepting two services at once.
    if (!(await this.reserveDriver(driverId))) {
      throw new BadRequestException('You are not available to take this service');
    }

    const updatedService = await this.claimService(serviceId, driverId, ServiceStatus.DRIVER_ACCEPTED);
    if (!updatedService) {
      this.servicesGateway.broadcastDriverOfferTaken(driverId, {
        serviceId,
        status: ServiceStatus.DRIVER_ACCEPTED,
      });
      throw new BadRequestException('La oferta ya no está disponible');
    }

    this.servicesGateway.broadcastDriverAccepted(serviceId, {
      serviceId,
      status: updatedService.status,
      driverId,
    });
    this.servicesGateway.broadcastDriverAssigned(serviceId, {
      serviceId,
      driver: await this.getDriverSummary(driverId),
    });

    return updatedService;
  }

  /** Atomically takes an approved, free driver off the market. False if they were not free. */
  private async reserveDriver(driverId: string, evenIfOffline = false): Promise<boolean> {
    const free = evenIfOffline ? this.notReserved() : { available: true };
    const reserved = await this.userModel.findOneAndUpdate(
      { _id: driverId, role: UserRole.DRIVER, isApproved: true, isActiveDriver: true, ...free },
      { $set: { available: false, reservedAt: new Date() } },
    ).exec();
    if (!reserved) {
      return false;
    }
    await this.syncDriverAvailability(driverId, false);
    return true;
  }

  private async hasLeftTooMany(driverId: string): Promise<boolean> {
    const left = await this.serviceModel.countDocuments({
      // Those without a reason were booked and returned in time, or not started: they limit booking.
      bookingReturns: { $elemMatch: { driverId, reason: { $ne: null }, at: { $gt: fromNow(-24 * HOUR_MS) } } },
    });
    return left >= MAX_TRIPS_LEFT_PER_DAY;
  }

  /**
   * Puts a driver back on the market, unless they went offline, lost approval in the meantime or
   * have left too many trips.
   * Best effort: the trip change it follows is already saved and must still be announced.
   * With `reservedUntil`, reservations made after that moment are kept.
   */
  private async releaseDriver(driverId: string, reservedUntil?: Date): Promise<void> {
    try {
      const available = !(await this.hasLeftTooMany(driverId));
      const released = await this.userModel.findOneAndUpdate(
        { _id: driverId, role: UserRole.DRIVER, isApproved: true, isActiveDriver: true, reservedAt: reservedUntil ? { $lte: reservedUntil } : { $ne: null } },
        { $set: { available }, $unset: { reservedAt: 1 } },
      ).exec();
      if (released) {
        await this.syncDriverAvailability(driverId, available);
      }
    } catch (err) {
      this.logger.error(`[assignment] could not release driver ${driverId}: ${(err as Error).message}`);
    }
  }

  /** Ends a driver's reservation without putting them back on the market. */
  private async takeOffline(driverId: string): Promise<void> {
    try {
      await this.userModel.updateOne({ _id: driverId }, { $set: { available: false }, $unset: { reservedAt: 1 } }).exec();
      await this.syncDriverAvailability(driverId, false);
    } catch (err) {
      this.logger.error(`[assignment] could not take driver ${driverId} offline: ${(err as Error).message}`);
    }
  }

  /** Mirrors availability on the live location and tells the driver's app. */
  private async syncDriverAvailability(driverId: string, available: boolean): Promise<void> {
    // updatedAt is left alone: refreshing it would keep a stale position alive past its TTL.
    // Best effort: matching filters on the driver's own availability, which is already saved.
    try {
      await this.driverLocationModel.updateOne(
        { driverId: new Types.ObjectId(driverId) },
        { $set: { isActive: available } },
      ).exec();
    } catch (err) {
      this.logger.warn(`[location] could not sync driver ${driverId}: ${(err as Error).message}`);
    }
    this.servicesGateway.broadcastDriverAvailabilityChanged(driverId, { driverId, available });
  }

  /**
   * Gives the service to a reserved driver. Only the first caller wins: the filter requires the
   * service to still be unassigned. The reservation is undone if the claim is lost or fails.
   */
  private claimService(serviceId: string, driverId: string, status: ServiceStatus) {
    const acceptedAt = status === ServiceStatus.DRIVER_ACCEPTED ? { acceptedAt: new Date() } : {};
    return this.claim(
      serviceId,
      driverId,
      { status: ServiceStatus.SEARCHING_DRIVER, $or: [{ driverId: { $exists: false } }, { driverId: null }] },
      { driverId, status, ...acceptedAt },
    );
  }

  private async claim(
    serviceId: string,
    driverId: string,
    expected: Record<string, unknown>,
    changes: { status: ServiceStatus; driverId?: string; acceptedAt?: Date },
  ) {
    try {
      const claimed = await this.serviceModel.findOneAndUpdate(
        { _id: serviceId, ...expected },
        { $set: changes },
        { new: true },
      ).exec();
      if (!claimed) await this.releaseDriver(driverId);
      return claimed;
    } catch (err) {
      // The write may have been applied and only its reply lost: then the driver does have the trip.
      // If that cannot be checked either, the reservation simply lapses.
      const unclaimed = await this.serviceModel.exists({ _id: serviceId, driverId, status: changes.status }).then((s) => !s, () => false);
      if (unclaimed) await this.releaseDriver(driverId);
      throw err;
    }
  }

  private async getDriverSummary(driverId: string) {
    const driver = Types.ObjectId.isValid(driverId)
      ? await this.userModel.findById(driverId).select('name phone vehicle rating documents').lean().exec()
      : null;
    return {
      driverId,
      name: driver?.name,
      phone: driver?.phone,
      vehicle: driver?.vehicle,
      rating: driver?.rating || undefined,
      // Changes with the photo, so the app knows when to ask for it again.
      photoAt: driver?.documents?.find(({ kind, problem }) => kind === DocumentKind.PHOTO && !problem)?.uploadedAt,
    };
  }

  private async getClientContact(userId: string) {
    const user = Types.ObjectId.isValid(userId)
      ? await this.userModel.findById(userId).select('name phone rating').lean().exec()
      : null;
    return user ? { name: user.name, phone: user.phone, rating: user.rating || undefined } : undefined;
  }

  /** An accept in progress has no service yet, so looking for an active trip cannot see it. */
  notReserved() {
    return { $or: [{ reservedAt: null }, { reservedAt: { $lt: new Date(Date.now() - this.reservationMs) } }] };
  }

  /** Whether the other side of a trip depends on this user right now. */
  async isOnTrip(userId: string): Promise<boolean> {
    return !!(await this.serviceModel.exists({
      $or: [{ userId }, { driverId: userId }],
      status: { $in: ACTIVE_TRIP_STATUSES },
    }));
  }

  /** Cancels what a client had pending and returns what a driver had booked. */
  async leaveAllTrips(actor: Pick<AuthenticatedUser, 'userId' | 'role'>): Promise<void> {
    const { userId } = actor;
    const pending = await this.serviceModel
      .find({ userId, status: { $in: CLIENT_CANCELLABLE_STATUSES } }).select('_id').lean();
    for (const { _id } of pending) {
      await this.cancelByClient(String(_id), actor as AuthenticatedUser);
    }
    await this.releaseAllBookings(userId);
    if (await this.isOnTrip(userId)) {
      throw new Error('a trip started meanwhile');
    }
  }

  private async releaseAllBookings(driverId: string): Promise<void> {
    const bookings = await this.serviceModel.find({ driverId, status: ServiceStatus.BOOKED }).select('_id').lean();
    for (const { _id } of bookings) {
      await this.releaseBooking(String(_id), driverId, false);
    }
  }

  /** Leaves trips as history for the other side, without the homes of who requested them. */
  async eraseTraces(userId: string): Promise<void> {
    // About one kilometer: enough to know the area.
    const blur = ([lng, lat]: number[]) => [Math.round(lng * 100) / 100, Math.round(lat * 100) / 100];
    const trips = await this.serviceModel
      .find({ userId }).select('originAddress destinationAddress origin destination').lean();
    for (const trip of trips) {
      await this.serviceModel.updateOne({ _id: trip._id }, {
        $set: {
          originAddress: areaOf(trip.originAddress),
          destinationAddress: areaOf(trip.destinationAddress),
          'origin.coordinates': blur(trip.origin.coordinates),
          'destination.coordinates': blur(trip.destination.coordinates),
        },
        $unset: { notes: 1 },
      });
    }
    await this.driverLocationModel.deleteOne({ driverId: new Types.ObjectId(userId) });
    this.servicesGateway.disconnectUser(userId);
  }

  async setDriverAvailability(userId: string, available: boolean) {
    const driver = await this.userModel.findById(userId).select('isApproved isActiveDriver').lean().exec();
    if (!driver) {
      throw new NotFoundException('User not found');
    }
    if (available) {
      if (!driver.isApproved || !driver.isActiveDriver) {
        throw new ForbiddenException('Tu cuenta de conductor está pendiente de aprobación');
      }
      if (await this.hasActiveTrip(userId)) {
        throw new ConflictException('Termina tu viaje activo antes de recibir nuevas solicitudes');
      }
      if (await this.hasLeftTooMany(userId)) {
        throw new ConflictException(
          `Dejaste ${MAX_TRIPS_LEFT_PER_DAY} viajes en las últimas 24 horas. Podrás recibir solicitudes cuando pase ese tiempo`,
        );
      }
    }

    const updated = await this.userModel
      .findOneAndUpdate(
        { _id: userId, ...(available ? this.notReserved() : {}) },
        { $set: { available }, $unset: { reservedAt: 1 } },
        { new: true },
      )
      .select('-passwordHash')
      .lean()
      .exec();
    if (!updated) {
      throw new ConflictException('Termina tu viaje activo antes de recibir nuevas solicitudes');
    }
    await this.syncDriverAvailability(userId, available);
    return updated;
  }

  /** Approving enables the driver; revoking also takes them off the market. */
  async setDriverApproval(driverId: string, approved: boolean, seenPlate?: string) {
    const driver = { _id: driverId, role: UserRole.DRIVER, deletedAt: null };
    const updated = Types.ObjectId.isValid(driverId)
      ? await this.userModel
        .findOneAndUpdate(
          { ...driver, ...(approved && seenPlate ? { vehiclePlate: seenPlate } : {}) },
          { $set: { isApproved: approved, isActiveDriver: approved, ...(approved ? { approvedAt: new Date() } : { available: false }) } },
          { new: true },
        )
        .select('-passwordHash')
        .lean()
        .exec()
      : null;
    if (!updated) {
      if (seenPlate && Types.ObjectId.isValid(driverId) && await this.userModel.exists(driver)) {
        throw new ConflictException('El conductor cambió de vehículo. Actualiza la lista para revisarlo');
      }
      throw new NotFoundException(`Driver with id ${driverId} not found`);
    }
    if (!approved) {
      await this.syncDriverAvailability(driverId, false);
      await this.releaseAllBookings(driverId);
    }
    return updated;
  }

  /** Nobody has checked the new vehicle, so the driver goes back to review. */
  async changeDriverVehicle(driverId: string, { vehicleType, cargoCapacity, ...dto }: ChangeVehicleDto) {
    if (await this.isOnTrip(driverId)) {
      throw new ConflictException('Tienes un trasteo en curso. Podrás cambiar de vehículo cuando termine.');
    }
    const vehicle = { plate: dto.plate.trim().toUpperCase(), brand: dto.brand.trim(), model: dto.model.trim() };
    const { matchedCount } = await this.userModel.updateOne(
      { _id: driverId, role: UserRole.DRIVER, deletedAt: null, ...this.notReserved() },
      // One update: the documents of the old vehicle must never look good for the new one.
      [{
        $set: {
          vehicle: { $literal: vehicle }, vehicleType,
          vehiclePlate: { $literal: vehicle.plate }, vehicleBrand: { $literal: vehicle.brand },
          ...(cargoCapacity ? { cargoCapacity } : {}),
          isApproved: false, isActiveDriver: false, available: false,
          documents: {
            $map: {
              input: { $ifNull: ['$documents', []] },
              as: 'document',
              in: {
                $cond: [
                  { $in: ['$$document.kind', [DocumentKind.OWNERSHIP_CARD, DocumentKind.SOAT]] },
                  { $mergeObjects: ['$$document', { problem: DocumentProblem.OTHER_VEHICLE }] },
                  '$$document',
                ],
              },
            },
          },
        },
      }],
      { updatePipeline: true },
    ).exec();
    if (!matchedCount) {
      throw new ConflictException('Estás tomando un trasteo en este momento. Intenta de nuevo en un minuto.');
    }
    await this.syncDriverAvailability(driverId, false);
    await this.releaseAllBookings(driverId);
    return { vehicle, vehicleType, isApproved: false };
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
        status: { $in: ACTIVE_TRIP_STATUSES },
      }).select('_id').lean();
      if (activeService) {
        targetServiceId = activeService._id.toString();
      }
    }

    if (targetServiceId) {
      this.servicesGateway.broadcastDriverLocation(targetServiceId, {
        serviceId: targetServiceId,
        driverId: userId,
        coordinates,
        timestamp: Date.now(),
      });
    }

    return updatedLocation;
  }

  /** `searchStartedAt` identifies this search: it stops if another one replaced it. */
  private async runAssignmentCascade(serviceId: string, searchStartedAt: Date): Promise<void> {
    const startedAt = Date.now();
    const isReplaced = (service: Service) =>
      service.assignment?.startedAt?.getTime() !== searchStartedAt.getTime();
    const isOver = (service: Service) =>
      isReplaced(service)
      || normalizeServiceStatus(service.status as ServiceStatus) !== ServiceStatus.SEARCHING_DRIVER
      || !!service.driverId;
    let clientRating: number | undefined;

    for (let radiusIndex = 0; radiusIndex < this.assignmentRadiiMeters.length; radiusIndex += 1) {
      if (Date.now() - startedAt >= this.maxAssignmentMs) {
        await this.markAssignmentTerminal(serviceId, ServiceStatus.CANCELED_BY_TIMEOUT);
        return;
      }

      const service = await this.findOne(serviceId);
      if (isOver(service)) {
        return;
      }
      clientRating ??= (await this.getClientContact(service.userId))?.rating;

      const radiusMeters = this.assignmentRadiiMeters[radiusIndex];
      const excludedDriverIds = new Set([
        ...(await this.driversWithBookingSoon()),
        ...(await this.serviceModel.distinct('bookingReturns.driverId', { _id: serviceId })).map(String),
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

      const { matchedCount } = await this.serviceModel.updateOne(
        {
          _id: serviceId,
          status: ServiceStatus.SEARCHING_DRIVER,
          'assignment.startedAt': searchStartedAt,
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
      if (!matchedCount) {
        // Cancelled or taken while drivers were being looked up: nobody should be offered it.
        return;
      }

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
          pickupDistanceMeters: Math.round(driver.distanceInMeters),
          distanceInKm: service.distanceInKm,
          estimatedMinutes: service.estimatedMinutes,
          paymentMethod: service.paymentMethod,
          clientRating,
          helpersCount: service.helpersCount,
          scheduledAt: service.scheduledAt?.toISOString(),
          inventorySummary: this.summarizeInventory(service),
        });
      }

      await this.delay(this.batchTimeoutMs);

      const afterBatch = await this.findOne(serviceId);
      if (isReplaced(afterBatch)) {
        // Its offers were withdrawn then; the ones standing now belong to the new search.
        return;
      }
      if (isOver(afterBatch)) {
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
        { _id: serviceId, status: ServiceStatus.SEARCHING_DRIVER, 'assignment.startedAt': searchStartedAt },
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

  /** They would not be back in time from an immediate trip. */
  private async driversWithBookingSoon(): Promise<string[]> {
    const ids = await this.serviceModel.distinct('driverId', {
      status: ServiceStatus.BOOKED,
      // One left unattended long ago must not keep them without work.
      scheduledAt: { $gt: fromNow(-SCHEDULING.bookingGapMs), $lt: fromNow(SCHEDULING.startWindowMs) },
    });
    return ids.map(String);
  }

  /** A search for a scheduled move that found nobody waits for the next round. */
  private async postponeScheduledSearch(serviceId: string): Promise<boolean> {
    const { modifiedCount } = await this.serviceModel.updateOne(
      {
        _id: serviceId,
        status: ServiceStatus.SEARCHING_DRIVER,
        driverId: null,
        scheduledAt: { $gt: fromNow(-SCHEDULING.searchGraceMs) },
      },
      {
        $set: { status: ServiceStatus.SCHEDULED, nextSearchAt: fromNow(SCHEDULING.searchRetryMs) },
        $unset: { 'assignment.activeOfferBatchId': '' },
      },
    );
    if (modifiedCount) {
      this.servicesGateway.broadcastServiceUpdate(serviceId, { serviceId, status: ServiceStatus.SCHEDULED });
    }
    return modifiedCount > 0;
  }

  private async markAssignmentTerminal(serviceId: string, status: ServiceStatus): Promise<void> {
    if (await this.postponeScheduledSearch(serviceId)) {
      return;
    }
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
      [ServiceStatus.SCHEDULED]: [ServiceStatus.CANCELLED],
      [ServiceStatus.BOOKED]: [ServiceStatus.CANCELLED],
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

        const response = await fetch(url, { signal: AbortSignal.timeout(8000) });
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
