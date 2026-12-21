import { ApiProperty } from '@nestjs/swagger';
import { IsIn, registerDecorator } from 'class-validator';

const isLngLatPair = (value: unknown): boolean =>
  Array.isArray(value) &&
  value.length === 2 &&
  value.every((n) => typeof n === 'number' && Number.isFinite(n)) &&
  Math.abs(value[0]) <= 180 &&
  Math.abs(value[1]) <= 90;

/** Validates a GeoJSON position: exactly [longitude, latitude] within range. */
function IsLngLat() {
  return (target: object, propertyName: string) =>
    registerDecorator({
      name: 'isLngLat',
      target: target.constructor,
      propertyName,
      validator: {
        validate: isLngLatPair,
        defaultMessage: () => 'coordinates must be a valid [longitude, latitude] pair',
      },
    });
}

export class GeoPointDto {
  @ApiProperty({ example: 'Point' })
  @IsIn(['Point'])
  type: 'Point';

  @ApiProperty({
    type: [Number],
    example: [-74.08175, 4.60971],
    description: 'GeoJSON coordinates in [longitude, latitude] order',
  })
  @IsLngLat()
  coordinates: [number, number];
}
