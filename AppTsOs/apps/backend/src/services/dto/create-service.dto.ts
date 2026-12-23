import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsDefined,
  IsEnum,
  IsInt,
  IsISO8601,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { GeoPointDto } from './geo-point.dto';
import { PaymentMethod, ServiceType } from '@trasteos/shared';
import { MAX_FLOOR } from './quote-service.dto';

class LargeInventoryItemDto {
  @ApiProperty({ example: 'Nevera' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(60)
  type: string;

  @ApiProperty({ example: 1 })
  @IsInt()
  @Min(1)
  @Max(50)
  @Type(() => Number)
  quantity: number;

  @ApiPropertyOptional({ example: false })
  @IsBoolean()
  @IsOptional()
  requiresDisassembly?: boolean;
}

class ServiceInventoryDto {
  @ApiProperty({ example: 3 })
  @IsInt()
  @Min(0)
  @Type(() => Number)
  rooms: number;

  @ApiProperty({ type: [LargeInventoryItemDto], example: [{ type: 'Sofá', quantity: 1, requiresDisassembly: false }] })
  @IsArray()
  @ArrayMaxSize(30)
  @ValidateNested({ each: true })
  @Type(() => LargeInventoryItemDto)
  largeItems: LargeInventoryItemDto[];

  @ApiProperty({ example: 12 })
  @IsInt()
  @Min(0)
  @Type(() => Number)
  boxesEstimated: number;

  @ApiProperty({ example: true })
  @IsBoolean()
  hasFragileItems: boolean;

  @ApiProperty({ example: false })
  @IsBoolean()
  hasStairsOrigin: boolean;

  @ApiProperty({ example: true })
  @IsBoolean()
  hasStairsDestination: boolean;

  @ApiPropertyOptional({ example: 2 })
  @IsInt()
  @Min(0)
  @Max(MAX_FLOOR)
  @IsOptional()
  @Type(() => Number)
  floorOrigin?: number;

  @ApiPropertyOptional({ example: 4 })
  @IsInt()
  @Min(0)
  @Max(MAX_FLOOR)
  @IsOptional()
  @Type(() => Number)
  floorDestination?: number;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  elevatorOrigin?: boolean;

  @ApiPropertyOptional({ example: false })
  @IsBoolean()
  @IsOptional()
  elevatorDestination?: boolean;
}

export class CreateServiceDto {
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

  @ApiProperty({ example: 'Calle 123' })
  @IsString()
  @IsNotEmpty()
  originAddress: string;

  @ApiProperty({ example: 'Avenida 45' })
  @IsString()
  @IsNotEmpty()
  destinationAddress: string;

  @ApiProperty({ enum: ServiceType, example: ServiceType.MEDIUM })
  @IsEnum(ServiceType)
  vehicleType: ServiceType;

  /** Accepted for older app versions but ignored: the server computes the price. */
  @ApiPropertyOptional({ example: 30000, deprecated: true })
  @IsNumber()
  @IsOptional()
  totalPrice?: number;

  @ApiProperty({ type: ServiceInventoryDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => ServiceInventoryDto)
  inventory: ServiceInventoryDto;

  @ApiPropertyOptional({ example: 1, enum: [0, 1, 2], default: 0 })
  @IsInt()
  @Min(0)
  @Max(2)
  @IsOptional()
  @Type(() => Number)
  helpersCount?: 0 | 1 | 2;

  @ApiPropertyOptional({ example: 'La entrada es por la calle 12', maxLength: 300 })
  @IsString()
  @MaxLength(300)
  @IsOptional()
  notes?: string;

  @ApiPropertyOptional({ enum: PaymentMethod, default: PaymentMethod.CASH })
  @IsEnum(PaymentMethod)
  @IsOptional()
  paymentMethod?: PaymentMethod;

  @ApiPropertyOptional({ example: '2027-01-15T13:00:00.000Z', description: 'Entre 2 horas y 60 días después' })
  @IsISO8601({ strict: true })
  @IsOptional()
  scheduledAt?: string;
}
