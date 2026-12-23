/** What went wrong in a trip, told to the admin by one of its sides. */
export enum ReportReason {
  DAMAGED_ITEMS = 'DAMAGED_ITEMS',
  EXTRA_CHARGE = 'EXTRA_CHARGE',
  NO_SHOW = 'NO_SHOW',
  BEHAVIOR = 'BEHAVIOR',
  NOT_PAID = 'NOT_PAID',
  NOT_AS_DESCRIBED = 'NOT_AS_DESCRIBED',
  OTHER = 'OTHER',
}
