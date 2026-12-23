import { IsOptional, IsString, IsNumber } from 'class-validator';

/**
 * Fields a driver may edit. Rating, approval and availability are deliberately
 * absent: they are owned by the platform or by their own endpoint. So are the type
 * and plate of the vehicle: changing them requires a new review.
 */
export class UpdateDriverDto {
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
