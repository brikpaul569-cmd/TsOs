import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

/** Upper bound for a Google call, so a slow upstream never hangs a client request. */
const REQUEST_TIMEOUT_MS = 8000;

interface RouteMetrics {
  distanceInKm: number;
  estimatedMinutes: number;
  polyline?: string;
}

@Injectable()
export class MapsService {
  private readonly logger = new Logger(MapsService.name);

  constructor(private readonly configService: ConfigService) {}

  /** Network failures and timeouts degrade to a non-ok response, like any other upstream error. */
  private async request(url: URL): Promise<Response> {
    try {
      const response = await fetch(url, { signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) });
      // Read here so a body that stalls is covered by the timeout too.
      return new Response(await response.text(), { status: response.status });
    } catch (err) {
      this.logger.warn(`[maps] request failed: ${(err as Error).name}`);
      return new Response(null, { status: 504 });
    }
  }

  async autocomplete(input: string): Promise<Array<{ placeId: string; description: string; mainText: string }>> {
    const apiKey = this.configService.get<string>('GOOGLE_MAPS_API_KEY');
    // ponytail: sin API key retorna vacío — el frontend maneja gracefully.
    // upgrade: cuando GOOGLE_MAPS_API_KEY esté activa en .env, esto funciona sin cambios.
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

    const response = await this.request(url);
    if (!response.ok) {
      this.logger.warn(`[autocomplete] HTTP ${response.status}`);
      return [];
    }
    const data = await response.json();
    if (data.status !== 'OK' && data.status !== 'ZERO_RESULTS') {
      this.logger.warn(`[autocomplete] API status: ${data.status}`);
      return [];
    }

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

    const response = await this.request(url);
    if (!response.ok) {
      this.logger.warn(`[placeDetails] HTTP ${response.status}`);
      return null;
    }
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
    // ponytail: sin key retorna null — el frontend omite la polilínea y sigue funcionando.
    // upgrade: cuando GOOGLE_MAPS_API_KEY esté activa, la polilínea se dibuja automáticamente.
    if (!apiKey) {
      return null;
    }

    const url = new URL('https://maps.googleapis.com/maps/api/directions/json');
    url.searchParams.set('origin', `${originLat},${originLng}`);
    url.searchParams.set('destination', `${destLat},${destLng}`);
    url.searchParams.set('departure_time', 'now');
    url.searchParams.set('key', apiKey);
    url.searchParams.set('language', 'es');

    const response = await this.request(url);
    if (!response.ok) {
      this.logger.warn(`[directions] HTTP ${response.status}`);
      return null;
    }
    const data = await response.json();
    if (data.status !== 'OK') {
      this.logger.warn(`[directions] API status: ${data.status}`);
      return null;
    }
    const route = data.routes?.[0];
    const leg = route?.legs?.[0];
    if (!leg) return null;

    return {
      distanceInKm: Number((leg.distance.value / 1000).toFixed(2)),
      estimatedMinutes: Math.ceil((leg.duration_in_traffic?.value ?? leg.duration.value) / 60),
      polyline: route.overview_polyline?.points,
    };
  }
}
