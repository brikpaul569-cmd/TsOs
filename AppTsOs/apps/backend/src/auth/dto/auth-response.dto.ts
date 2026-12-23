import { ApiProperty } from '@nestjs/swagger';
import { DocumentKind, UserRole } from '@trasteos/shared';

class VehicleInfoDto {
  @ApiProperty({ example: 'ABC-123' })
  plate?: string;

  @ApiProperty({ example: 'Toyota' })
  brand?: string;

  @ApiProperty({ example: 'Corolla' })
  model?: string;
}

class DocumentDto {
  @ApiProperty({ enum: DocumentKind, required: false })
  kind?: string;

  @ApiProperty({ example: 'document.pdf' })
  filename: string;

  @ApiProperty({ example: 'https://example.com/document.pdf' })
  url: string;

  @ApiProperty({ example: 'identity', required: false })
  type?: string;

  @ApiProperty({ required: false })
  uploadedAt?: string;

  @ApiProperty({ required: false })
  verified?: boolean;
}

export class AuthUserResponseDto {
  @ApiProperty({ example: '507f1f77bcf86cd799439011' })
  id: string;

  @ApiProperty({ example: 'Juan Pérez' })
  name: string;

  @ApiProperty({ example: 'juan@example.com' })
  email: string;

  @ApiProperty({ example: '+573001234567' })
  phone: string;

  @ApiProperty({ enum: UserRole })
  role: UserRole;

  @ApiProperty({ example: true })
  isApproved: boolean;

  @ApiProperty({ example: true })
  isActiveDriver: boolean;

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

  @ApiProperty({ example: true, required: false })
  available?: boolean;

  @ApiProperty({ example: 4.8, required: false })
  rating?: number;

  @ApiProperty({ type: [DocumentDto], required: false })
  documents?: DocumentDto[];
}

export class AuthResponseDto {
  @ApiProperty({ example: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...' })
  accessToken: string;

  @ApiProperty({ example: '507f1f77bcf86cd799439011' })
  userId: string;

  @ApiProperty({ type: AuthUserResponseDto })
  user: AuthUserResponseDto;
}
