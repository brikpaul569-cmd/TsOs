import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { Equals, IsDate, IsEnum, IsOptional, IsString, MaxLength } from 'class-validator';
import { ReportReason } from '@trasteos/shared';

export class CreateReportDto {
  @ApiProperty({ enum: ReportReason })
  @IsEnum(ReportReason)
  reason: ReportReason;

  @ApiPropertyOptional({ maxLength: 500 })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  details?: string;
}

export class ResolveReportDto {
  @ApiProperty({ example: true })
  @Equals(true)
  resolved: true;

  @ApiProperty({ description: 'Del reporte que se vio: si ya hay algo nuevo, no se cierra' })
  @Type(() => Date)
  @IsDate()
  reportedAt: Date;
}
