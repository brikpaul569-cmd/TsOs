import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEnum, IsNumber, IsOptional, IsPositive } from 'class-validator';
import { DriverVehicleType } from '@trasteos/shared';
import { VehicleDto } from '../../auth/dto/register-driver.dto';

export class ChangeVehicleDto extends VehicleDto {
  @ApiProperty({ enum: DriverVehicleType })
  @IsEnum(DriverVehicleType)
  vehicleType: DriverVehicleType;

  @ApiPropertyOptional({ example: 1500, description: 'En kilos' })
  @IsOptional()
  @IsNumber()
  @IsPositive()
  cargoCapacity?: number;
}
