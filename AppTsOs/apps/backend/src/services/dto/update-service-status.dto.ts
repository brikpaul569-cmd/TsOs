import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEnum, IsOptional, IsString } from 'class-validator';
import { ServiceStatus } from '@trasteos/shared';

export class UpdateServiceStatusDto {
  @ApiProperty({ enum: ServiceStatus, example: ServiceStatus.SEARCHING_DRIVER })
  @IsEnum(ServiceStatus)
  status: ServiceStatus;

  @ApiPropertyOptional({ example: '647c2c3b5d4e6f001234abcd' })
  @IsOptional()
  @IsString()
  driverId?: string;
}
