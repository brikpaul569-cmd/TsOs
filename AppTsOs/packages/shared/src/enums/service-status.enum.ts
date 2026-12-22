export enum ServiceStatus {
  CREATED = 'CREATED',
  SEARCHING_DRIVER = 'SEARCHING_DRIVER',
  DRIVER_ASSIGNED = 'DRIVER_ASSIGNED',
  DRIVER_ACCEPTED = 'DRIVER_ACCEPTED',
  DRIVER_ARRIVED = 'DRIVER_ARRIVED',
  LOADING = 'LOADING',
  IN_TRANSIT = 'IN_TRANSIT',
  UNLOADING = 'UNLOADING',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
  NO_DRIVERS_AVAILABLE = 'NO_DRIVERS_AVAILABLE',
  CANCELED_BY_TIMEOUT = 'CANCELED_BY_TIMEOUT',
  /** For a later date, waiting for a driver to book it. */
  SCHEDULED = 'SCHEDULED',
  /** For a later date and with a driver, who has not set off yet. */
  BOOKED = 'BOOKED',

  PENDING = 'PENDING',
  SEARCHING = 'SEARCHING',
  ASSIGNED = 'ASSIGNED',
  ON_WAY = 'ON_WAY',
  ARRIVED = 'ARRIVED',
  DELIVERED = 'DELIVERED',
}

export const ServiceStatusMap: Record<ServiceStatus, ServiceStatus> = {
  [ServiceStatus.CREATED]: ServiceStatus.CREATED,
  [ServiceStatus.PENDING]: ServiceStatus.CREATED,
  [ServiceStatus.SEARCHING_DRIVER]: ServiceStatus.SEARCHING_DRIVER,
  [ServiceStatus.SEARCHING]: ServiceStatus.SEARCHING_DRIVER,
  [ServiceStatus.DRIVER_ASSIGNED]: ServiceStatus.DRIVER_ASSIGNED,
  [ServiceStatus.ASSIGNED]: ServiceStatus.DRIVER_ASSIGNED,
  [ServiceStatus.DRIVER_ACCEPTED]: ServiceStatus.DRIVER_ACCEPTED,
  [ServiceStatus.ON_WAY]: ServiceStatus.DRIVER_ACCEPTED,
  [ServiceStatus.DRIVER_ARRIVED]: ServiceStatus.DRIVER_ARRIVED,
  [ServiceStatus.ARRIVED]: ServiceStatus.DRIVER_ARRIVED,
  [ServiceStatus.LOADING]: ServiceStatus.LOADING,
  [ServiceStatus.IN_TRANSIT]: ServiceStatus.IN_TRANSIT,
  [ServiceStatus.UNLOADING]: ServiceStatus.UNLOADING,
  [ServiceStatus.DELIVERED]: ServiceStatus.UNLOADING,
  [ServiceStatus.COMPLETED]: ServiceStatus.COMPLETED,
  [ServiceStatus.CANCELLED]: ServiceStatus.CANCELLED,
  [ServiceStatus.NO_DRIVERS_AVAILABLE]: ServiceStatus.NO_DRIVERS_AVAILABLE,
  [ServiceStatus.CANCELED_BY_TIMEOUT]: ServiceStatus.CANCELED_BY_TIMEOUT,
  [ServiceStatus.SCHEDULED]: ServiceStatus.SCHEDULED,
  [ServiceStatus.BOOKED]: ServiceStatus.BOOKED,
};

export const normalizeServiceStatus = (status: ServiceStatus): ServiceStatus => ServiceStatusMap[status] ?? status;
