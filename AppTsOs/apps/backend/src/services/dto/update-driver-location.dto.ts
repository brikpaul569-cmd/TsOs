import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDefined,
  IsNumber,
  IsOptional,
  IsString,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { GeoPointDto } from './geo-point.dto';

export class UpdateDriverLocationDto {
  @ApiProperty({ type: GeoPointDto })
  @IsDefined()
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
