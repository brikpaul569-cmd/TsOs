import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsArray, IsBoolean, IsIn, IsNotEmpty, IsNumber, IsOptional, IsString, Min, ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';

class GeoPointDto {
  @ApiProperty({ example: 'Point' })
  @IsString()
  @IsIn(['Point'])
  type: 'Point';

  @ApiProperty({ type: [Number], example: [-74.08100, 4.60990], description: 'GeoJSON coordinates in [longitude, latitude] order' })
  @IsArray()
  @IsNumber({}, { each: true })
  @IsNotEmpty()
  @Type(() => Number)
  coordinates: [number, number];
}

export class UpdateDriverLocationDto {
  @ApiProperty({ type: GeoPointDto })
  @ValidateNested()
  @Type(() => GeoPointDto)
  origin: GeoPointDto;

  @ApiPropertyOptional({ example: '647c2c3b5d4e6f001234abcd' })
  @IsOptional()
  @IsString()
  serviceId?: string;

  @ApiPropertyOptional({ example: 125.5, description: 'Heading in degrees from the device GPS/compass' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  heading?: number;

  @ApiPropertyOptional({ example: 8.4, description: 'Speed in meters per second from the device GPS' })
  @IsNumber()
  @Min(0)
  @IsOptional()
  @Type(() => Number)
  speed?: number;

  @ApiPropertyOptional({ example: true })
  @IsBoolean()
  @IsOptional()
  isActive?: boolean;
}
