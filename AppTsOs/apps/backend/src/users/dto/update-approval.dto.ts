import { ApiProperty } from '@nestjs/swagger';
import { IsBoolean } from 'class-validator';

export class UpdateApprovalDto {
  @ApiProperty({ example: true })
  @IsBoolean()
  approved: boolean;
}
