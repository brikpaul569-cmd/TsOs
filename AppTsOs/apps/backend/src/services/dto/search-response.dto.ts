import { ApiProperty } from '@nestjs/swagger';

class VehicleInfoDto {
  @ApiProperty({ example: 'ABC-123', required: false })
  plate?: string;

  @ApiProperty({ example: 'Toyota', required: false })
  brand?: string;

  @ApiProperty({ example: 'Corolla', required: false })
  model?: string;
}

export class QuoteResponseDto {
  @ApiProperty({ example: 15.5 })
  distanceInKm: number;

  @ApiProperty({ example: 55 })
  estimatedMinutes: number;

  @ApiProperty({ example: 25000 })
  baseFare: number;

  @ApiProperty({ example: 4800 })
  pricePerKm: number;

  @ApiProperty({ example: 450 })
  pricePerMinute: number;

  @ApiProperty({ example: 1 })
  helpersCount: number;

  @ApiProperty({ example: 45000 })
  helperFare: number;

  @ApiProperty({ example: 10000 })
  peakHourSurcharge: number;

  @ApiProperty({ example: 2, description: 'Pisos por escaleras, sumando recogida y entrega' })
  stairsFloors: number;

  @ApiProperty({ example: 17500, description: 'Valor por piso y ayudante' })
  stairsFarePerFloor: number;

  @ApiProperty({ example: 35000 })
  stairsSurcharge: number;

  @ApiProperty({ example: 208000 })
  estimatedPrice: number;

  @ApiProperty({ example: 'COP' })
  currency: string;
}

export class DriverSearchResultDto {
  @ApiProperty({ example: '507f1f77bcf86cd799439011' })
  driverId: string;

  @ApiProperty({ example: 'Carlos Rodríguez' })
  name: string;

  @ApiProperty({ example: '+573121234567' })
  phone: string;

  @ApiProperty({ type: VehicleInfoDto, required: false })
  vehicle?: VehicleInfoDto;

  @ApiProperty({ example: 'LARGE', required: false })
  vehicleType?: string;

  @ApiProperty({ example: 'ABC-123', required: false })
  vehiclePlate?: string;

  @ApiProperty({ example: 'Toyota', required: false })
  vehicleBrand?: string;

  @ApiProperty({ example: 'White', required: false })
  vehicleColor?: string;

  @ApiProperty({ example: 1000, required: false })
  cargoCapacity?: number;

  @ApiProperty({ example: 4.9, required: false })
  rating?: number;

  @ApiProperty({ example: 2500 })
  distanceInMeters: number;
}
