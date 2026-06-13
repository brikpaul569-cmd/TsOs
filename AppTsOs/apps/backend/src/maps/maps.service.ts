import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

interface RouteMetrics {
  distanceInKm: number;
  estimatedMinutes: number;
  polyline?: string;
}

@Injectable()
export class MapsService {
  constructor(private readonly configService: ConfigService) {}

  async autocomplete(input: string): Promise<Array<{ placeId: string; description: string; mainText: string }>> {
    const apiKey = this.configService.get<string>('GOOGLE_MAPS_API_KEY');
    if (!apiKey || input.trim().length < 3) {
      return [];
    }

    const url = new URL('https://maps.googleapis.com/maps/api/place/autocomplete/json');
    url.searchParams.set('input', input);
    url.searchParams.set('key', apiKey);
    url.searchParams.set('language', 'es');
    url.searchParams.set('components', 'country:co');
    url.searchParams.set('location', '4.6097,-74.0817');
    url.searchParams.set('radius', '50000');

    const response = await fetch(url.toString());
    const data = await response.json();

    return (data.predictions ?? []).map((item: Record<string, unknown>) => ({
      placeId: String(item.place_id ?? ''),
      description: String(item.description ?? ''),
      mainText: String((item.structured_formatting as Record<string, unknown>)?.main_text ?? item.description ?? ''),
    }));
  }

  async getPlaceDetails(placeId: string): Promise<{ location: { lat: number; lng: number }; address: string } | null> {
    const apiKey = this.configService.get<string>('GOOGLE_MAPS_API_KEY');
    if (!apiKey || !placeId) {
      return null;
    }

    const url = new URL('https://maps.googleapis.com/maps/api/place/details/json');
    url.searchParams.set('place_id', placeId);
    url.searchParams.set('fields', 'geometry,formatted_address');
    url.searchParams.set('key', apiKey);
    url.searchParams.set('language', 'es');

    const response = await fetch(url.toString());
    const data = await response.json();
    const result = data.result;
    if (!result?.geometry?.location) {
      return null;
    }

    return {
      location: {
        lat: result.geometry.location.lat,
        lng: result.geometry.location.lng,
      },
      address: result.formatted_address ?? '',
    };
  }

  async getDirections(
    originLat: number,
    originLng: number,
    destLat: number,
    destLng: number,
  ): Promise<RouteMetrics | null> {
    const apiKey = this.configService.get<string>('GOOGLE_MAPS_API_KEY');
    if (!apiKey) {
      return null;
    }

    const url = new URL('https://maps.googleapis.com/maps/api/directions/json');
    url.searchParams.set('origin', `${originLat},${originLng}`);
    url.searchParams.set('destination', `${destLat},${destLng}`);
    url.searchParams.set('departure_time', 'now');
    url.searchParams.set('key', apiKey);
    url.searchParams.set('language', 'es');

    const response = await fetch(url.toString());
    const data = await response.json();
    const route = data.routes?.[0];
    const leg = route?.legs?.[0];
    if (!leg) {
      return null;
    }

    return {
      distanceInKm: Number((leg.distance.value / 1000).toFixed(2)),
      estimatedMinutes: Math.ceil((leg.duration_in_traffic?.value ?? leg.duration.value) / 60),
      polyline: route.overview_polyline?.points,
    };
  }
}
