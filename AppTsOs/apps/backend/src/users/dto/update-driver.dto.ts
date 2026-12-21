import { IsOptional, IsString, IsNumber, IsEnum } from 'class-validator';
import { DriverVehicleType } from '@trasteos/shared';

/**
 * Fields a driver may edit. Rating, approval and availability are deliberately
 * absent: they are owned by the platform or by their own endpoint.
 */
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
}
