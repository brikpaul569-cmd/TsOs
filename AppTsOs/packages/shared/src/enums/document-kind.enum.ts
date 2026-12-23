/** What a driver sends, as a photo, to be approved. */
export enum DocumentKind {
  LICENSE = 'LICENSE',
  OWNERSHIP_CARD = 'OWNERSHIP_CARD',
  SOAT = 'SOAT',
  /** Of the driver, for their clients to recognize them. */
  PHOTO = 'PHOTO',
}

/** Why a photo has to be sent again. */
export enum DocumentProblem {
  BLURRY = 'BLURRY',
  EXPIRED = 'EXPIRED',
  WRONG_DOCUMENT = 'WRONG_DOCUMENT',
  DATA_MISMATCH = 'DATA_MISMATCH',
  /** Set by the server when the driver changes vehicle. */
  OTHER_VEHICLE = 'OTHER_VEHICLE',
}
