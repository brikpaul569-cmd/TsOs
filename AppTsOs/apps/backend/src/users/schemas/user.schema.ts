import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { DocumentKind, DocumentProblem, UserRole, DriverVehicleType } from '@trasteos/shared';

@Schema({ _id: false })
export class Vehicle {
  @Prop({ required: false })
  plate?: string;

  @Prop({ required: false })
  brand?: string;

  @Prop({ required: false })
  model?: string;
}

@Schema({ timestamps: true })
export class User extends Document {
  @Prop({ required: true })
  name: string;

  @Prop({ required: true, unique: true, index: true, lowercase: true, trim: true })
  email: string;

  @Prop({ required: true, select: false })
  passwordHash: string;

  @Prop({ required: true })
  phone: string;

  @Prop({ required: true, type: String, enum: UserRole })
  role: UserRole;

  @Prop({ type: Vehicle, required: false })
  vehicle?: Vehicle;

  @Prop({ type: String, enum: DriverVehicleType, required: false })
  vehicleType?: DriverVehicleType;

  @Prop({ required: false })
  vehiclePlate?: string;

  @Prop({ required: false })
  vehicleBrand?: string;

  @Prop({ required: false })
  vehicleColor?: string;

  @Prop({ required: false })
  cargoCapacity?: number;

  @Prop({ default: false })
  available: boolean;

  /** Set while a trip holds this driver. Cleared if they go offline, so they are not put back online. */
  @Prop({ required: false })
  reservedAt?: Date;

  @Prop({ default: 0 })
  rating: number;

  /** Closed for good: it cannot sign in or act. Its personal data may still be being erased. */
  @Prop({ required: false, index: { sparse: true } })
  deletedAt?: Date;

  /** Last attempt at erasing its personal data. */
  @Prop({ required: false })
  eraseTriedAt?: Date;

  /** When its personal data was gone. */
  @Prop({ required: false })
  erasedAt?: Date;

  @Prop({ default: false })
  isApproved: boolean;

  /** Documents sent later have not been seen by whoever approved. */
  @Prop({ required: false })
  approvedAt?: Date;

  @Prop({ default: false })
  isActiveDriver: boolean;

  @Prop({
    type: [{
      // Missing in the ones sent without saying what they are.
      kind: { type: String, enum: Object.values(DocumentKind) },
      filename: String,
      url: String,
      // `type` must be nested: a bare `type: String` makes Mongoose cast the whole entry to a string.
      type: { type: String },
      uploadedAt: Date,
      verified: Boolean,
      // Goes away with the photo it is about.
      problem: { type: String, enum: Object.values(DocumentProblem) },
    }],
    default: [],
  })
  documents?: Array<{
    kind?: DocumentKind;
    filename: string;
    url: string;
    type?: string;
    uploadedAt?: Date;
    verified?: boolean;
    problem?: DocumentProblem;
  }>;

  /** Addresses the user chose to keep. Only sent to them. */
  @Prop({ type: [{ _id: false, address: String, latitude: Number, longitude: Number }], default: undefined, select: false })
  places?: { address: string; latitude: number; longitude: number }[];

  @Prop({
    type: {
      type: String,
      enum: ['Point'],
      default: 'Point'
    },
    coordinates: {
      type: [Number],
      default: [0, 0]
    }
  })
  lastLocation: {
    type: string;
    coordinates: [number, number];
  };
}

export const UserSchema = SchemaFactory.createForClass(User);

// Registrar el índice geoespacial 2dsphere en lastLocation
UserSchema.index({ lastLocation: '2dsphere' });
