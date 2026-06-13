import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsEnum, IsNotEmpty, IsNumber, IsOptional, IsPhoneNumber, IsString, MinLength, ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';
import { DriverVehicleType } from '@trasteos/shared';

export class VehicleDto {
  @ApiProperty({ example: 'ABC123' })
  @IsString()
  @IsNotEmpty()
  plate: string;

  @ApiProperty({ example: 'Nissan' })
  @IsString()
  @IsNotEmpty()
  brand: string;

  @ApiProperty({ example: 'Urvan' })
  @IsString()
  @IsNotEmpty()
  model: string;
}

export class RegisterDriverDto {
  @ApiProperty({ example: 'Conductor Prueba' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiProperty({ example: 'driver1@example.com' })
  @IsEmail()
  email: string;

  @ApiProperty({ example: 'seedPassword123' })
  @IsString()
  @MinLength(8)
  password: string;

  @ApiProperty({ example: '+573001234567' })
  @IsPhoneNumber()
  phone: string;

  @ApiProperty({ type: VehicleDto })
  @ValidateNested()
  @Type(() => VehicleDto)
  vehicle: VehicleDto;

  @ApiPropertyOptional({ enum: DriverVehicleType, example: DriverVehicleType.CAMIONETA })
  @IsOptional()
  @IsEnum(DriverVehicleType)
  vehicleType?: DriverVehicleType;

  @ApiPropertyOptional({ example: '#FFFFFF' })
  @IsOptional()
  @IsString()
  vehicleColor?: string;

  @ApiPropertyOptional({ example: 800 })
  @IsOptional()
  @IsNumber()
  cargoCapacity?: number;
}
