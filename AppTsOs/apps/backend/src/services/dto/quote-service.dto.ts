import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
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

export const MAX_FLOOR = 60;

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

  /** The first floor is at street level. */
  @ApiPropertyOptional({ example: 3 })
  @IsInt()
  @Min(0)
  @Max(MAX_FLOOR)
  @IsOptional()
  @Type(() => Number)
  floorOrigin?: number;

  @ApiPropertyOptional({ example: 1 })
  @IsInt()
  @Min(0)
  @Max(MAX_FLOOR)
  @IsOptional()
  @Type(() => Number)
  floorDestination?: number;

  @ApiPropertyOptional({ example: false })
  @IsBoolean()
  @IsOptional()
  elevatorOrigin?: boolean;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  elevatorDestination?: boolean;
}
