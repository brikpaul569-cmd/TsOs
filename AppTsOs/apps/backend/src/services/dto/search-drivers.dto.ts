import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsArray, IsIn, IsNotEmpty, IsNumber, IsOptional, IsString, ValidateNested, IsEnum } from 'class-validator';
import { Type } from 'class-transformer';
import { DriverVehicleType } from '@trasteos/shared';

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

export class SearchDriversDto {
  @ApiProperty({ type: GeoPointDto })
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
  maxDistanceMeters?: number;
}
