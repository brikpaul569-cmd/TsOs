import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional, IsString } from 'class-validator';

export class DriverResponseDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  accept: boolean;

  @ApiPropertyOptional({ example: 'No estoy disponible en este momento' })
  @IsOptional()
  @IsString()
  reason?: string;
}
