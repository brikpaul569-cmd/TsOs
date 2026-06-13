import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEmail, IsEnum, IsNotEmpty, IsOptional, IsPhoneNumber, IsString, MinLength } from 'class-validator';
import { UserRole } from '@trasteos/shared';

export class RegisterUserDto {
  @ApiProperty({ example: 'Usuario Prueba' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiProperty({ example: 'user1@example.com' })
  @IsEmail()
  email: string;

  @ApiProperty({ example: 'seedPassword123' })
  @IsString()
  @MinLength(8)
  password: string;

  @ApiProperty({ example: '+573001234568' })
  @IsPhoneNumber()
  phone: string;

  @ApiPropertyOptional({ enum: UserRole, example: UserRole.USER })
  @IsOptional()
  @IsEnum(UserRole)
  role?: UserRole;
}
