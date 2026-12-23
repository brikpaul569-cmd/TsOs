const PNG_HEADER = 8;
const ORIENTATION = 0x0112;

/**
 * The same picture without what the camera wrote in it: phones record where a photo was taken, which
 * would tell others where someone lives. Which way is up and the colors are kept.
 */
export function withoutMetadata(content: Buffer): Buffer {
  return content[0] === 0xff ? cleanJpeg(content) : cleanPng(content);
}

function cleanJpeg(content: Buffer): Buffer {
  const kept: Buffer[] = [];
  let orientation = 1;
  let at = 2;
  while (at + 4 <= content.length && content[at] === 0xff) {
    const marker = content[at + 1];
    const end = at + 2 + content.readUInt16BE(at + 2);
    if (end > content.length) break;
    const body = content.subarray(at + 4, end);
    if (marker === 0xe1) orientation = orientationOf(body) ?? orientation;
    if (isPicture(marker, body)) kept.push(content.subarray(at, end));
    at = end;
    if (marker !== 0xda) continue;

    // The picture itself has no length: it goes on until the next marker.
    const scan = at;
    while (at < content.length && !(content[at] === 0xff && !isScanData(content[at + 1]))) at++;
    kept.push(content.subarray(scan, at));
    if (content[at + 1] === 0xd9) {
      // Some phones hide a video, or a larger copy, after the end.
      kept.push(content.subarray(at, at + 2));
      return joinJpeg(content, orientation, kept);
    }
  }
  // Cut short or broken: the rest stays as it came.
  return joinJpeg(content, orientation, [...kept, content.subarray(at)]);
}

/** Escaped bytes, restarts and padding. */
const isScanData = (next: number) => next === 0x00 || next === 0xff || (next >= 0xd0 && next <= 0xd7);

/** Everything but comments and what apps add, except the segments that change how it looks. */
function isPicture(marker: number, body: Buffer): boolean {
  if (marker === 0xfe) return false;
  if (marker < 0xe0 || marker > 0xef) return true;
  const startsWith = (text: string) => body.subarray(0, text.length).toString('latin1') === text;
  return (marker === 0xe0 && startsWith('JFIF\0'))
    || (marker === 0xe2 && startsWith('ICC_PROFILE\0'))
    || (marker === 0xee && startsWith('Adobe'));
}

function joinJpeg(content: Buffer, orientation: number, kept: Buffer[]): Buffer {
  return Buffer.concat([content.subarray(0, 2), ...(orientation === 1 ? [] : [orientationSegment(orientation)]), ...kept]);
}

/** From 1 to 8, or null if it does not say. */
function orientationOf(exif: Buffer): number | null {
  if (exif.subarray(0, 6).toString('latin1') !== 'Exif\0\0') return null;
  const tiff = exif.subarray(6);
  const little = tiff.subarray(0, 2).toString('latin1') === 'II';
  const u16 = (at: number) => (at + 2 > tiff.length ? 0 : little ? tiff.readUInt16LE(at) : tiff.readUInt16BE(at));
  if (tiff.length < 8) return null;
  const directory = little ? tiff.readUInt32LE(4) : tiff.readUInt32BE(4);
  for (let i = 0, count = u16(directory); i < count; i++) {
    const entry = directory + 2 + i * 12;
    if (entry + 12 > tiff.length) return null;
    if (u16(entry) !== ORIENTATION) continue;
    const value = u16(entry + 8);
    return value >= 1 && value <= 8 ? value : null;
  }
  return null;
}

/** A whole Exif segment that says nothing else. */
function orientationSegment(orientation: number): Buffer {
  return Buffer.from([
    0xff, 0xe1, 0, 34, ...Buffer.from('Exif\0\0', 'latin1'),
    ...Buffer.from('MM'), 0, 42, 0, 0, 0, 8,
    0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0,
    0, 0, 0, 0,
  ]);
}

function cleanPng(content: Buffer): Buffer {
  const kept = [content.subarray(0, PNG_HEADER)];
  let at = PNG_HEADER;
  while (at + 12 <= content.length) {
    const end = at + 12 + content.readUInt32BE(at);
    if (end > content.length) break;
    const type = content.subarray(at + 4, at + 8).toString('latin1');
    if (!['eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'].includes(type)) kept.push(content.subarray(at, end));
    at = end;
    if (type === 'IEND') return Buffer.concat(kept);
  }
  return Buffer.concat([...kept, content.subarray(at)]);
}
