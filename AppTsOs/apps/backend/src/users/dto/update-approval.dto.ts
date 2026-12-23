import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional, IsString } from 'class-validator';

export class UpdateApprovalDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  approved: boolean;

  @ApiPropertyOptional({ description: 'Del vehículo que se revisó: si el conductor ya lo cambió, no se aprueba' })
  @IsOptional()
  @IsString()
  vehiclePlate?: string;
}
