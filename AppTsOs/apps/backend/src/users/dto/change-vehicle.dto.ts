import { ApiProperty } from '@nestjs/swagger';
import { IsEnum } from 'class-validator';
import { DriverVehicleType } from '@trasteos/shared';
import { VehicleDto } from '../../auth/dto/register-driver.dto';

export class ChangeVehicleDto extends VehicleDto {
  @ApiProperty({ enum: DriverVehicleType })
  @IsEnum(DriverVehicleType)
  vehicleType: DriverVehicleType;
}
