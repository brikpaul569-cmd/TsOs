import { IsOptional, IsString, IsNumber, IsBoolean, IsEnum } from 'class-validator';
import { DriverVehicleType } from '@trasteos/shared';

export class UpdateDriverDto {
  @IsOptional()
  @IsEnum(DriverVehicleType)
  vehicleType?: DriverVehicleType;

  @IsOptional()
  @IsString()
  vehiclePlate?: string;

  @IsOptional()
  @IsString()
  vehicleBrand?: string;

  @IsOptional()
  @IsString()
  vehicleColor?: string;

  @IsOptional()
  @IsNumber()
  cargoCapacity?: number;

  @IsOptional()
  @IsBoolean()
  available?: boolean;

  @IsOptional()
  @IsNumber()
  rating?: number;
}
