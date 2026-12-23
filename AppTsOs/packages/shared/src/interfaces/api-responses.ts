import { UserRole } from '../enums/user-role.enum';
import { ServiceStatus } from '../enums/service-status.enum';

export interface AuthUserResponse {
  id: string;
  name: string;
  email: string;
  phone: string;
  role: UserRole;
  isApproved: boolean;
  isActiveDriver: boolean;
  vehicle?: {
    plate?: string;
    brand?: string;
    model?: string;
  };
  vehicleType?: string;
  vehiclePlate?: string;
  vehicleBrand?: string;
  vehicleColor?: string;
  cargoCapacity?: number;
  available?: boolean;
  rating?: number;
  /** How many photos an admin sent back and the driver has not replaced. */
  documentsToResend?: number;
  documents?: Array<{
    kind?: string;
    filename: string;
    url: string;
    type?: string;
    uploadedAt?: string;
    verified?: boolean;
  }>;
}

export interface AuthResponse {
  accessToken: string;
  userId: string;
  user: AuthUserResponse;
}

export interface QuoteResponse {
  distanceInKm: number;
  estimatedMinutes: number;
  baseFare: number;
  pricePerKm: number;
  pricePerMinute: number;
  helpersCount: 0 | 1 | 2;
  helperFare: number;
  peakHourSurcharge: number;
  stairsFloors: number;
  stairsFarePerFloor: number;
  stairsSurcharge: number;
  estimatedPrice: number;
  currency: 'COP';
}

export interface DriverSearchResult {
  driverId: string;
  name: string;
  phone: string;
  vehicle?: {
    plate?: string;
    brand?: string;
    model?: string;
  };
  vehicleType?: string;
  vehiclePlate?: string;
  vehicleBrand?: string;
  vehicleColor?: string;
  cargoCapacity?: number;
  rating?: number;
  distanceInMeters: number;
}
