import { ApiProperty } from '@nestjs/swagger';
import { IsEnum } from 'class-validator';
import { DriverCancelReason } from '@trasteos/shared';

export class DriverCancelDto {
  @ApiProperty({ enum: DriverCancelReason })
  @IsEnum(DriverCancelReason)
  reason: DriverCancelReason;
}
