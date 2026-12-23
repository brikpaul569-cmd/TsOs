import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsLatitude, IsLongitude, IsNotEmpty, IsNumber, IsString, MaxLength, ValidateNested } from 'class-validator';

class SavedPlaceDto {
  @ApiProperty({ example: 'Calle 45 # 13-20, Chapinero, Bogotá' })
  @IsString()
  @IsNotEmpty()
  @MaxLength(300)
  address: string;

  @ApiProperty({ example: 4.65 })
  @IsNumber()
  @IsLatitude()
  latitude: number;

  @ApiProperty({ example: -74.06 })
  @IsNumber()
  @IsLongitude()
  longitude: number;
}

export class SavedPlacesDto {
  @ApiProperty({ type: [SavedPlaceDto] })
  @IsArray()
  @ArrayMaxSize(10)
  @ValidateNested({ each: true })
  @Type(() => SavedPlaceDto)
  places: SavedPlaceDto[];
}
