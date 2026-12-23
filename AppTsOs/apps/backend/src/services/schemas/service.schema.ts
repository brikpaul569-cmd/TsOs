import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { DriverCancelReason, PaymentMethod, ServiceStatus, ServiceType, UserRole } from '@trasteos/shared';

@Schema({ _id: false })
export class LargeInventoryItem {
  @Prop({ required: true, trim: true })
  type: string;

  @Prop({ required: true, min: 1 })
  quantity: number;

  @Prop({ default: false })
  requiresDisassembly?: boolean;
}

@Schema({ _id: false })
export class ServiceInventory {
  @Prop({ required: true, min: 0 })
  rooms: number;

  @Prop({ type: [LargeInventoryItem], default: [] })
  largeItems: LargeInventoryItem[];

  @Prop({ required: true, min: 0 })
  boxesEstimated: number;

  @Prop({ required: true })
  hasFragileItems: boolean;

  @Prop({ required: true })
  hasStairsOrigin: boolean;

  @Prop({ required: true })
  hasStairsDestination: boolean;

  @Prop({ required: false, min: 0 })
  floorOrigin?: number;

  @Prop({ required: false, min: 0 })
  floorDestination?: number;

  @Prop({ required: false })
  elevatorOrigin?: boolean;

  @Prop({ required: false })
  elevatorDestination?: boolean;
}

export enum ServiceEvidenceType {
  LOADING = 'LOADING',
  UNLOADING = 'UNLOADING',
  DAMAGE = 'DAMAGE',
  DISPUTE = 'DISPUTE',
  COMPLETION = 'COMPLETION',
}

@Schema({ _id: false })
export class ServiceEvidence {
  @Prop({ required: true, type: String, enum: ServiceEvidenceType })
  type: ServiceEvidenceType;

  @Prop({ required: true })
  url: string;

  @Prop({ required: true, index: true })
  uploadedBy: string;

  @Prop({ required: true, default: Date.now })
  uploadedAt: Date;

  @Prop({ required: false, trim: true })
  note?: string;
}

@Schema({ _id: false })
export class ServiceAssignment {
  @Prop({ default: 'BATCH_NEAREST' })
  strategy: string;

  @Prop({ default: 3 })
  batchSize: number;

  @Prop({ default: 15 })
  batchTimeoutSeconds: number;

  @Prop({ default: 90 })
  maxSearchSeconds: number;

  @Prop({ default: 0 })
  currentBatch: number;

  @Prop({ default: 0 })
  currentRadiusMeters: number;

  @Prop({ required: false })
  activeOfferBatchId?: string;

  @Prop({ type: [String], default: [] })
  offeredDriverIds: string[];

  @Prop({ type: [String], default: [] })
  rejectedDriverIds: string[];

  @Prop({ type: [String], default: [] })
  expiredDriverIds: string[];

  @Prop({ required: false })
  startedAt?: Date;

  @Prop({ required: false })
  lastBatchAt?: Date;

  @Prop({ required: false })
  expiresAt?: Date;
}

@Schema({ timestamps: true })
export class Service extends Document {
  @Prop({ required: true, index: true })
  userId: string;

  @Prop({ required: false, index: true })
  driverId?: string;

  @Prop({ required: false })
  acceptedAt?: Date;

  /** Agreed time of the move. Empty when it is requested for right now. */
  @Prop({ required: false })
  scheduledAt?: Date;

  /** When to look for a driver again, after a search for a scheduled move found none. */
  @Prop({ required: false })
  nextSearchAt?: Date;

  /** Drivers who booked or accepted it and did not do it. Internal: never part of a response. */
  @Prop({ type: [{ _id: false, driverId: String, at: Date, reason: String }], default: undefined, select: false })
  bookingReturns?: { driverId: string; at: Date; reason?: DriverCancelReason }[];

  /** Only when the driver ended the trip. */
  @Prop({ required: false, type: String, enum: DriverCancelReason })
  cancelReason?: DriverCancelReason;

  @Prop({ type: String, enum: PaymentMethod, default: PaymentMethod.CASH })
  paymentMethod: PaymentMethod;

  /** Of the route, as quoted. */
  @Prop({ required: false })
  distanceInKm?: number;

  @Prop({ required: false })
  estimatedMinutes?: number;

  @Prop({ required: false })
  completedAt?: Date;

  /** When the driver confirmed having been paid. */
  @Prop({ required: false })
  paidAt?: Date;

  @Prop({ required: false, type: String, enum: UserRole })
  cancelledBy?: UserRole;

  @Prop({ required: false })
  cancelledAt?: Date;

  @Prop({
    type: {
      type: String,
      enum: ['Point'],
      default: 'Point'
    },
    coordinates: {
      type: [Number],
      required: true
    }
  })
  origin: {
    type: string;
    coordinates: [number, number];
  };

  @Prop({
    type: {
      type: String,
      enum: ['Point'],
      default: 'Point'
    },
    coordinates: {
      type: [Number],
      required: true
    }
  })
  destination: {
    type: string;
    coordinates: [number, number];
  };

  @Prop({ required: true })
  originAddress: string;

  @Prop({ required: true })
  destinationAddress: string;

  @Prop({ required: true, type: String, enum: ServiceStatus, default: ServiceStatus.CREATED })
  status: ServiceStatus;

  @Prop({ required: true, type: String, enum: ServiceType })
  vehicleType: ServiceType;

  @Prop({ required: true })
  totalPrice: number;

  @Prop({ required: true, type: ServiceInventory })
  inventory: ServiceInventory;

  /** From the client to the assigned driver, such as how to get in. */
  @Prop({ required: false, trim: true, maxlength: 300 })
  notes?: string;

  @Prop({ type: [ServiceEvidence], default: [] })
  evidence: ServiceEvidence[];

  @Prop({ type: Number, enum: [0, 1, 2], default: 0, required: true })
  helpersCount: 0 | 1 | 2;

  @Prop({ type: ServiceAssignment, default: () => ({}) })
  assignment: ServiceAssignment;
}

export const ServiceSchema = SchemaFactory.createForClass(Service);

// Registrar el índice espacial 2dsphere en el origen para búsquedas geoespaciales eficientes
ServiceSchema.index({ origin: '2dsphere' });
// Open list, overlap checks and the job that launches due searches.
ServiceSchema.index({ status: 1, scheduledAt: 1 });
// The daily limits count what a driver left.
ServiceSchema.index({ 'bookingReturns.driverId': 1 }, { sparse: true });
