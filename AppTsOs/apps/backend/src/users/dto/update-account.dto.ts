import { ApiProperty } from '@nestjs/swagger';
import { IsPhoneNumber } from 'class-validator';

export class UpdateAccountDto {
  @ApiProperty({ example: '+573001234567' })
  @IsPhoneNumber()
  phone: string;
}
