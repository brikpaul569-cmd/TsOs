import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ArrayMaxSize, IsArray, IsEnum, IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { RatingTag } from '@trasteos/shared';

export class RateServiceDto {
  @ApiProperty({ example: 5, minimum: 1, maximum: 5 })
  @IsInt()
  @Min(1)
  @Max(5)
  stars: number;

  @ApiPropertyOptional({ enum: RatingTag, isArray: true })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(6)
  @IsEnum(RatingTag, { each: true })
  tags?: RatingTag[];

  @ApiPropertyOptional({ maxLength: 300 })
  @IsOptional()
  @IsString()
  @MaxLength(300)
  comment?: string;
}
