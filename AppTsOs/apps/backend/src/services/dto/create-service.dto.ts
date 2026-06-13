import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsArray,
  IsBoolean,
  IsEnum,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { ServiceType } from '@trasteos/shared';

class GeoPointDto {
  @ApiProperty({ example: 'Point' })
  @IsString()
  @IsIn(['Point'])
  type: 'Point';

  @ApiProperty({ type: [Number], example: [-74.08175, 4.60971], description: 'GeoJSON coordinates in [longitude, latitude] order' })
  @IsArray()
  @IsNumber({}, { each: true })
  @IsNotEmpty()
  @Type(() => Number)
  coordinates: [number, number];
}

class LargeInventoryItemDto {
  @ApiProperty({ example: 'Nevera' })
  @IsString()
  @IsNotEmpty()
  type: string;

  @ApiProperty({ example: 1 })
  @IsInt()
  @Min(1)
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
  @IsOptional()
  @Type(() => Number)
  floorOrigin?: number;

  @ApiPropertyOptional({ example: 4 })
  @IsInt()
  @Min(0)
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
  @ValidateNested()
  @Type(() => GeoPointDto)
  origin: GeoPointDto;

  @ApiProperty({ type: GeoPointDto })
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

  @ApiProperty({ example: 30000 })
  @IsNumber()
  totalPrice: number;

  @ApiProperty({ type: ServiceInventoryDto })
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
}
