import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsDefined,
  IsEnum,
  IsNumber,
  IsOptional,
  Max,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { GeoPointDto } from './geo-point.dto';
import { DriverVehicleType } from '@trasteos/shared';

export class SearchDriversDto {
  @ApiProperty({ type: GeoPointDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => GeoPointDto)
  origin: GeoPointDto;

  @ApiPropertyOptional({ enum: DriverVehicleType })
  @IsOptional()
  @IsEnum(DriverVehicleType)
  vehicleType?: DriverVehicleType;

  @ApiPropertyOptional({ example: 10000 })
  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(50000)
  maxDistanceMeters?: number;
}
