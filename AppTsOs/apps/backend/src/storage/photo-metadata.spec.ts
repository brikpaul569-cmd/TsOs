import { withoutMetadata } from './photo-metadata';

const segment = (marker: number, body: Buffer) => {
  const head = Buffer.from([0xff, marker, 0, 0]);
  head.writeUInt16BE(body.length + 2, 2);
  return Buffer.concat([head, body]);
};
const chunk = (type: string, body: string) => {
  const size = Buffer.alloc(4);
  size.writeUInt32BE(body.length);
  return Buffer.concat([size, Buffer.from(type + body), Buffer.alloc(4)]);
};

/** Orientation, plus text where the coordinates would be. */
const exif = (order: 'II' | 'MM', orientation: number) => {
  const tiff = Buffer.alloc(26);
  const [u16, u32] = order === 'II'
    ? [tiff.writeUInt16LE.bind(tiff), tiff.writeUInt32LE.bind(tiff)]
    : [tiff.writeUInt16BE.bind(tiff), tiff.writeUInt32BE.bind(tiff)];
  tiff.write(order, 0, 'latin1');
  u16(42, 2);
  u32(8, 4);
  u16(1, 8);
  u16(0x0112, 10);
  u16(3, 12);
  u32(1, 14);
  u16(orientation, 18);
  return Buffer.concat([Buffer.from('Exif\0\0', 'latin1'), tiff, Buffer.from('GPS 4.65,-74.06')]);
};

describe('withoutMetadata', () => {
  const start = Buffer.from([0xff, 0xd8]);
  const table = segment(0xdb, Buffer.from('table'));
  const profile = segment(0xe2, Buffer.from('ICC_PROFILE\0colors', 'latin1'));
  const image = Buffer.concat([segment(0xda, Buffer.from('scan')), Buffer.from([1, 2, 0xff, 0, 3, 0xff, 0xd9])]);

  it.each(['II', 'MM'] as const)('removes the place from a JPEG but keeps which way is up (%s)', (order) => {
    const clean = withoutMetadata(Buffer.concat([
      start, segment(0xe1, exif(order, 6)), segment(0xe1, Buffer.from('http://ns.adobe.com/xap GPS')),
      segment(0xfe, Buffer.from('comment GPS')), profile, table, image,
    ]));
    expect(clean.includes('GPS')).toBe(false);
    expect(clean.subarray(-Buffer.concat([profile, table, image]).length)).toEqual(Buffer.concat([profile, table, image]));
    // Cleaning it again finds the same orientation.
    expect(clean.includes(Buffer.from([0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, 6]))).toBe(true);
    expect(withoutMetadata(clean)).toEqual(clean);
  });

  it('drops what is hidden after the end of a JPEG', () => {
    const photo = Buffer.concat([start, table, image]);
    expect(withoutMetadata(Buffer.concat([photo, Buffer.from('video GPS')]))).toEqual(photo);
  });

  it('removes the texts of a PNG', () => {
    const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    const [size, data, end] = [chunk('IHDR', 'size'), chunk('IDAT', 'data'), chunk('IEND', '')];
    expect(withoutMetadata(Buffer.concat([
      signature, size, chunk('eXIf', 'GPS'), chunk('tEXt', 'GPS'), chunk('iTXt', 'GPS'), data, end, Buffer.from('GPS'),
    ]))).toEqual(Buffer.concat([signature, size, data, end]));
  });

  it('survives any broken file', () => {
    const whole = Buffer.concat([start, segment(0xe1, exif('II', 6)), table, image]);
    for (let length = 3; length < whole.length; length++) {
      expect(() => withoutMetadata(whole.subarray(0, length))).not.toThrow();
    }
    expect(() => withoutMetadata(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0xff, 0xff]))).not.toThrow();
  });
});
