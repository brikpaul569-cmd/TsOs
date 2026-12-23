import type { ServiceStatus } from './enums/service-status.enum';
import type { DriverVehicleType } from './enums/driver-vehicle-type.enum';
import type { PaymentMethod } from './enums/trip-closing.enum';

export interface DriverVehicleData {
  plate?: string;
  brand?: string;
  model?: string;
}

export interface DriverAssignedPayload {
  serviceId: string;
  driver: {
    driverId: string;
    name?: string;
    phone?: string;
    rating?: number;
    vehicle?: DriverVehicleData;
  };
}

export interface ServiceStatusPayload {
  serviceId: string;
  status: ServiceStatus;
  driverId?: string;
  event?: string;
}

export interface DriverLocationPayload {
  serviceId?: string;
  driverId?: string;
  coordinates: [number, number];
  timestamp?: number;
}

export interface DriverOfferPayload {
  serviceId: string;
  batchId: string;
  expiresAt: string;
  originAddress?: string;
  destinationAddress?: string;
  vehicleType?: string;
  totalPrice?: number;
  /** In a straight line from where the driver is. */
  pickupDistanceMeters?: number;
  /** Of the move itself, as quoted. Absent for those requested before it was stored. */
  distanceInKm?: number;
  estimatedMinutes?: number;
  paymentMethod?: PaymentMethod;
  /** Average given by other drivers. Absent while the client has none. */
  clientRating?: number;
  helpersCount?: 0 | 1 | 2;
  /** Only for moves that were scheduled in advance. */
  scheduledAt?: string;
  inventorySummary?: {
    rooms?: number;
    boxesEstimated?: number;
    largeItemsCount?: number;
    largeItems?: { type: string; quantity: number }[];
    floorOrigin?: number;
    floorDestination?: number;
    elevatorOrigin?: boolean;
    elevatorDestination?: boolean;
    hasFragileItems?: boolean;
  };
}

export interface AssignmentBatchPayload {
  serviceId: string;
  batchId?: string;
  batchNumber?: number;
  radiusMeters?: number;
  driverIds?: string[];
  status?: ServiceStatus;
}

export interface DriverAvailabilityPayload {
  driverId: string;
  available: boolean;
}

export interface SocketClientToServerEvents {
  joinService: (serviceId: string) => void;
  joinDriver: (driverId: string) => void;
}

export interface SocketServerToClientEvents {
  serviceUpdated: (payload: ServiceStatusPayload) => void;
  driverAssigned: (payload: DriverAssignedPayload) => void;
  driverAccepted: (payload: ServiceStatusPayload) => void;
  driverArrived: (payload: ServiceStatusPayload) => void;
  loadingStarted: (payload: ServiceStatusPayload) => void;
  inTransit: (payload: ServiceStatusPayload) => void;
  unloadingStarted: (payload: ServiceStatusPayload) => void;
  serviceCompleted: (payload: ServiceStatusPayload) => void;
  driverLocation: (payload: DriverLocationPayload) => void;
  'driver:offerReceived': (payload: DriverOfferPayload) => void;
  'driver:offerExpired': (payload: AssignmentBatchPayload) => void;
  'driver:offerTaken': (payload: AssignmentBatchPayload) => void;
  'service:batchExpanded': (payload: AssignmentBatchPayload) => void;
  'service:noDriversAvailable': (payload: AssignmentBatchPayload) => void;
  'service:canceledByTimeout': (payload: AssignmentBatchPayload) => void;
  'driver:availabilityChanged': (payload: DriverAvailabilityPayload) => void;
}
