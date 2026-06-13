import { ApiProperty } from '@nestjs/swagger';
import { IsNotEmpty, IsString } from 'class-validator';

export class AssignDriverDto {
  @ApiProperty({ example: '647c2c3b5d4e6f001234abcd' })
  @IsString()
  @IsNotEmpty()
  driverId: string;
}
