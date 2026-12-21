import { ApiProperty } from '@nestjs/swagger';
import {
  IsDefined,
  IsEnum,
  IsInt,
  IsISO8601,
  IsOptional,
  IsString,
  Max,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { GeoPointDto } from './geo-point.dto';
import { ServiceType } from '@trasteos/shared';

export class QuoteServiceDto {
  @ApiProperty({ type: GeoPointDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => GeoPointDto)
  origin: GeoPointDto;

  @ApiProperty({ type: GeoPointDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => GeoPointDto)
  destination: GeoPointDto;

  @ApiProperty({ enum: ServiceType, example: ServiceType.MEDIUM })
  @IsEnum(ServiceType)
  vehicleType: ServiceType;

  @ApiProperty({ example: 1, enum: [0, 1, 2], default: 0 })
  @IsInt()
  @Min(0)
  @Max(2)
  @Type(() => Number)
  helpersCount: 0 | 1 | 2;

  @ApiProperty({ example: '2026-06-05T14:30:00.000Z', required: false })
  @IsISO8601()
  @IsOptional()
  scheduledAt?: string;

  @ApiProperty({ example: 'Bogotá', required: false })
  @IsString()
  @IsOptional()
  city?: string;
}
