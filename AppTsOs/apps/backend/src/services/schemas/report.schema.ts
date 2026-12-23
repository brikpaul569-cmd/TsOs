import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { ReportReason, UserRole } from '@trasteos/shared';

/** A problem with a trip that an admin has to look at. */
@Schema()
export class Report extends Document {
  @Prop({ required: true })
  serviceId: string;

  @Prop({ required: true })
  reporterId: string;

  @Prop({ required: true, type: String, enum: UserRole })
  reporterRole: UserRole;

  /** Kept here because the trip may change driver later. */
  @Prop({ required: true })
  otherId: string;

  @Prop({ required: true, type: String, enum: ReportReason })
  reason: ReportReason;

  @Prop({ required: false, trim: true, maxlength: 500 })
  details?: string;

  @Prop({ required: true })
  reportedAt: Date;

  @Prop({ required: false })
  resolvedAt?: Date;
}

export const ReportSchema = SchemaFactory.createForClass(Report);

// One per side and trip, also when two requests arrive at once.
ReportSchema.index({ serviceId: 1, reporterId: 1 }, { unique: true });
ReportSchema.index({ resolvedAt: 1, reportedAt: 1 });
