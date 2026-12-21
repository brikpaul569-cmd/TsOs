import { Body, Controller, Get, Param, Post, Query, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { IsLatitude, IsLongitude } from 'class-validator';
import { MapsService } from './maps.service';

class DirectionsDto {
  @IsLatitude()
  originLat: number;

  @IsLongitude()
  originLng: number;

  @IsLatitude()
  destLat: number;

  @IsLongitude()
  destLng: number;
}

@Controller('maps')
@UseGuards(JwtAuthGuard)
export class MapsController {
  constructor(private readonly mapsService: MapsService) {}

  @Get('autocomplete')
  autocomplete(@Query('input') input: string) {
    return this.mapsService.autocomplete(input ?? '');
  }

  @Get('place-details/:placeId')
  getPlaceDetails(@Param('placeId') placeId: string) {
    return this.mapsService.getPlaceDetails(placeId);
  }

  @Post('directions')
  getDirections(@Body() body: DirectionsDto) {
    return this.mapsService.getDirections(
      body.originLat,
      body.originLng,
      body.destLat,
      body.destLng,
    );
  }
}
