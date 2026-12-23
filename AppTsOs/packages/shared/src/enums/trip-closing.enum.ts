/** Paid directly from the client to the driver; the app does not charge anything. */
export enum PaymentMethod {
  CASH = 'CASH',
  NEQUI = 'NEQUI',
  DAVIPLATA = 'DAVIPLATA',
}

/** Why a driver leaves a trip before loading. */
export enum DriverCancelReason {
  VEHICLE_PROBLEM = 'VEHICLE_PROBLEM',
  PERSONAL_PROBLEM = 'PERSONAL_PROBLEM',
  TOO_FAR = 'TOO_FAR',
  OTHER = 'OTHER',
  /** These two end the trip: another driver would find the same. */
  CLIENT_NO_SHOW = 'CLIENT_NO_SHOW',
  NOT_AS_DESCRIBED = 'NOT_AS_DESCRIBED',
}

export enum RatingTag {
  FRIENDLY = 'FRIENDLY',
  PUNCTUAL = 'PUNCTUAL',
  CAREFUL = 'CAREFUL',
  GOOD_VEHICLE = 'GOOD_VEHICLE',
  EVERYTHING_READY = 'EVERYTHING_READY',
  AS_DESCRIBED = 'AS_DESCRIBED',
  LATE = 'LATE',
  RUDE = 'RUDE',
  DAMAGED_ITEMS = 'DAMAGED_ITEMS',
  EXTRA_CHARGE = 'EXTRA_CHARGE',
  NOT_READY = 'NOT_READY',
  NOT_AS_DESCRIBED = 'NOT_AS_DESCRIBED',
  PAYMENT_PROBLEM = 'PAYMENT_PROBLEM',
}
