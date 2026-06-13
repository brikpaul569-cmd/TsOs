import { Injectable, Logger } from '@nestjs/common';
import { Client, PlaceAutocompleteType } from '@googlemaps/google-maps-services-js';

@Injectable()
export class MapsService {
  private client: Client;
  private readonly logger = new Logger(MapsService.name);
  private readonly apiKey = process.env.GOOGLE_MAPS_API_KEY;

  constructor() {
    this.client = new Client({});
  }

  async getAutocomplete(input: string) {
    try {
      const response = await this.client.placeAutocomplete({
        params: {
          input,
          key: this.apiKey,
          components: ['country:co'], // Restringido a Colombia para Trasteos Express
          types: PlaceAutocompleteType.address,
        },
      });

      return response.data.predictions.map((p) => ({
        description: p.description,
        placeId: p.place_id,
        mainText: p.structured_formatting.main_text,
        secondaryText: p.structured_formatting.secondary_text,
      }));
    } catch (e) {
      this.logger.error(`Error en Google Autocomplete: ${e.message}`);
      return [];
    }
  }

  async getPlaceDetails(placeId: string) {
    try {
      const response = await this.client.placeDetails({
        params: {
          place_id: placeId,
          key: this.apiKey,
          fields: ['geometry', 'formatted_address'],
        },
      });

      return {
        address: response.data.result.formatted_address,
        location: response.data.result.geometry.location,
      };
    } catch (e) {
      this.logger.error(`Error en Google PlaceDetails: ${e.message}`);
      throw e;
    }
  }
}