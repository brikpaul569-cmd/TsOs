import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { RatingTag } from '@trasteos/shared';

/** What one side of a trip thought of the other. Only the average is ever shown to users. */
@Schema({ timestamps: true })
export class Rating extends Document {
  @Prop({ required: true })
  serviceId: string;

  @Prop({ required: true })
  fromUserId: string;

  @Prop({ required: true, index: true })
  toUserId: string;

  @Prop({ required: true, min: 1, max: 5 })
  stars: number;

  @Prop({ type: [String], enum: RatingTag, default: [] })
  tags: RatingTag[];

  @Prop({ required: false, trim: true, maxlength: 300 })
  comment?: string;
}

export const RatingSchema = SchemaFactory.createForClass(Rating);

// One per side and trip, also when two requests arrive at once.
RatingSchema.index({ serviceId: 1, fromUserId: 1 }, { unique: true });
