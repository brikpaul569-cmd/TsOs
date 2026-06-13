import { Controller, Get, Query, Param, UseGuards } from '@nestjs/common';
import { MapsService } from './maps.service';
import { ApiTags, ApiOperation } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';

@ApiTags('Maps')
@Controller('maps')
@UseGuards(JwtAuthGuard)
export class MapsController {
  constructor(private readonly mapsService: MapsService) {}

  @Get('autocomplete')
  @ApiOperation({ summary: 'Busca direcciones en Colombia' })
  async autocomplete(@Query('input') input: string) {
    return this.mapsService.getAutocomplete(input);
  }

  @Get('place-details/:placeId')
  @ApiOperation({ summary: 'Obtiene coordenadas de un lugar específico' })
  async placeDetails(@Param('placeId') placeId: string) {
    return this.mapsService.getPlaceDetails(placeId);
  }
}