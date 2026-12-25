// Writes binary FBX 7.4, the version that Blender, Unity, Unreal, Maya and three.js all read.
// (Blender does not read the text form.) Layout: a header, a tree of nodes, a footer.

type Typed = Float64Array | Int32Array;
type Prop = { code: string; bytes: Uint8Array };
export type FbxNode = { name: string; props: Prop[]; kids: FbxNode[] };

const text = new TextEncoder();
const scalar = (code: string, size: number, set: (v: DataView) => void): Prop => { const v = new DataView(new ArrayBuffer(size)); set(v); return { code, bytes: new Uint8Array(v.buffer) }; };
const counted = (code: string, b: Uint8Array): Prop => { const out = new Uint8Array(b.length + 4); new DataView(out.buffer).setUint32(0, b.length, true); out.set(b, 4); return { code, bytes: out }; };

export const int = (x: number) => scalar('I', 4, v => v.setInt32(0, x, true));
export const long = (x: number) => scalar('L', 8, v => v.setBigInt64(0, BigInt(x), true));
export const bool = (x: boolean) => scalar('C', 1, v => v.setUint8(0, x ? 1 : 0));
export const double = (x: number) => scalar('D', 8, v => v.setFloat64(0, x, true));
export const str = (x: string) => counted('S', text.encode(x));
export const raw = (x: Uint8Array) => counted('R', x);
export const node = (name: string, props: Prop[] = [], kids: FbxNode[] = []): FbxNode => ({ name, props, kids });
// Objects carry their class inside their name, after two separator bytes.
export const named = (name: string, kind: string) => str(`${name}\x00\x01${kind}`);

export async function deflate(data: Uint8Array): Promise<Uint8Array> {
  const packed = new Blob([data as BlobPart]).stream().pipeThrough(new CompressionStream('deflate'));
  return new Uint8Array(await new Response(packed).arrayBuffer());
}
export async function array(a: Typed): Promise<Prop> {
  const z = await deflate(new Uint8Array(a.buffer, a.byteOffset, a.byteLength)), out = new Uint8Array(z.length + 12), v = new DataView(out.buffer);
  v.setUint32(0, a.length, true); v.setUint32(4, 1, true); v.setUint32(8, z.length, true); out.set(z, 12);
  return { code: a instanceof Float64Array ? 'd' : 'i', bytes: out };
}

// Properties70 entries: name, type, label, flags, values.
export const setting = (name: string, type: string, label: string, flags: string, ...values: Prop[]) => node('P', [str(name), str(type), str(label), str(flags), ...values]);

const bytes = (hex: string) => Uint8Array.from(hex.match(/../g)!, h => parseInt(h, 16));
const VERSION = 7400;
const HEAD = text.encode('Kaydara FBX Binary  \x00\x1a\x00');
// The SDK checks these three against each other; they are the ones for the fixed date below.
export const FILE_ID = bytes('28b32aebb624ccc2bfc8b02aa92bfcf1'), FILE_DATE = '1970-01-01 10:00:00:000';
const FOOT = bytes('fabcab09d0c8d466b176fb831cf7267e'), END = bytes('f85a8c6adef5d97eece90ce3758f290b');

const NULL_NODE = 13;
// An empty node list is still closed where a reader may look for children.
const closed = (n: FbxNode) => n.kids.length > 0 || n.props.length === 0;
const propBytes = (n: FbxNode) => n.props.reduce((s, p) => s + 1 + p.bytes.length, 0);
const measure = (n: FbxNode): number => 13 + n.name.length + propBytes(n) + n.kids.reduce((s, k) => s + measure(k), 0) + (closed(n) ? NULL_NODE : 0);

export function writeFbx(nodes: FbxNode[]): Uint8Array {
  const body = HEAD.length + 4 + nodes.reduce((s, n) => s + measure(n), 0) + NULL_NODE;
  const afterId = body + 16 + 4, pad = 16 - afterId % 16;
  const out = new Uint8Array(afterId + pad + 4 + 120 + 16), v = new DataView(out.buffer);
  let at = 0;
  const put = (b: Uint8Array) => { out.set(b, at); at += b.length; }, u32 = (x: number) => { v.setUint32(at, x, true); at += 4; };
  const write = (n: FbxNode) => {
    const start = at; at += 4;
    u32(n.props.length); u32(propBytes(n)); out[at++] = n.name.length; put(text.encode(n.name));
    for (const p of n.props) { out[at++] = p.code.charCodeAt(0); put(p.bytes); }
    n.kids.forEach(write);
    if (closed(n)) at += NULL_NODE;
    v.setUint32(start, at, true);
  };
  put(HEAD); u32(VERSION); nodes.forEach(write); at += NULL_NODE;
  put(FOOT); at += 4 + pad; u32(VERSION); at += 120; put(END);
  return out;
}

// A small PNG writer: a canvas would pass the colours through the browser's colour management.
export async function png(w: number, h: number, rgb: Uint8Array): Promise<Uint8Array> {
  const rows = new Uint8Array(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) rows.set(rgb.subarray(y * w * 3, (y + 1) * w * 3), y * (w * 3 + 1) + 1);
  const crc = (b: Uint8Array) => { let c = ~0; for (const x of b) { c ^= x; for (let i = 0; i < 8; i++) c = c & 1 ? c >>> 1 ^ 0xedb88320 : c >>> 1; } return ~c >>> 0; };
  const chunk = (kind: string, data: Uint8Array) => {
    const b = new Uint8Array(data.length + 12), d = new DataView(b.buffer);
    d.setUint32(0, data.length); b.set(text.encode(kind), 4); b.set(data, 8); d.setUint32(data.length + 8, crc(b.subarray(4, data.length + 8))); return b;
  };
  const head = new Uint8Array(13), d = new DataView(head.buffer); d.setUint32(0, w); d.setUint32(4, h); head[8] = 8; head[9] = 2;
  const parts = [bytes('89504e470d0a1a0a'), chunk('IHDR', head), chunk('IDAT', await deflate(rows)), chunk('IEND', new Uint8Array(0))];
  return new Uint8Array(await new Blob(parts as BlobPart[]).arrayBuffer());
}
