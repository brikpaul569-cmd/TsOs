import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { HydratedDocument, Types } from 'mongoose';

export type DriverLocationDocument = HydratedDocument<DriverLocation>;

@Schema({
  collection: 'driver_locations',
  timestamps: { createdAt: true, updatedAt: false },
})
export class DriverLocation {
  @Prop({ type: Types.ObjectId, ref: 'User', required: true, unique: true, index: true })
  driverId: Types.ObjectId;

  @Prop({
    type: {
      type: String,
      enum: ['Point'],
      default: 'Point',
      required: true,
    },
    coordinates: {
      type: [Number],
      required: true,
    },
  })
  location: {
    type: 'Point';
    coordinates: [number, number];
  };

  @Prop({ type: Number, default: 0 })
  heading: number;

  @Prop({ type: Number, default: 0 })
  speed: number;

  @Prop({ type: Boolean, default: true, index: true })
  isActive: boolean;

  @Prop({ type: Date, required: true, default: Date.now })
  updatedAt: Date;
}

export const DriverLocationSchema = SchemaFactory.createForClass(DriverLocation);

DriverLocationSchema.index({ location: '2dsphere' });
DriverLocationSchema.index({ updatedAt: 1 }, { expireAfterSeconds: 300 });
