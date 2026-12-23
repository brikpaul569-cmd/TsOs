import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsISO8601, IsOptional } from 'class-validator';

export class RetrySearchDto {
  @ApiPropertyOptional({ description: 'Nueva fecha y hora. Sin ella, se busca conductor de inmediato' })
  @IsOptional()
  @IsISO8601()
  scheduledAt?: string;
}
