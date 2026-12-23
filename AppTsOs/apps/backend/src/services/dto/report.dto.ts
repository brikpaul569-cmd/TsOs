import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Equals, IsEnum, IsOptional, IsString, MaxLength } from 'class-validator';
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
}
