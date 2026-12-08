// 生成 macOS 图标：AppIcon.iconset + AppIcon.icns + 菜单栏模版图标
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const ROOT = process.argv[2] || ".";
const RES = path.join(ROOT, "Resources");
const ICONSET = path.join(RES, "AppIcon.iconset");
fs.mkdirSync(ICONSET, { recursive: true });

const SS = 4;

function makeBuffer(size) {
  return Buffer.alloc(size * size * 4);
}

function setPixel(buffer, size, x, y, color) {
  if (x < 0 || y < 0 || x >= size || y >= size) return;
  const i = (y * size + x) * 4;
  buffer[i] = color[0];
  buffer[i + 1] = color[1];
  buffer[i + 2] = color[2];
  buffer[i + 3] = 255;
}

function insideRounded(px, py, x0, y0, x1, y1, r) {
  if (px < x0 || px > x1 || py < y0 || py > y1) return false;
  if (px < x0 + r && py < y0 + r) return Math.hypot(px - (x0 + r), py - (y0 + r)) <= r;
  if (px > x1 - r && py < y0 + r) return Math.hypot(px - (x1 - r), py - (y0 + r)) <= r;
  if (px < x0 + r && py > y1 - r) return Math.hypot(px - (x0 + r), py - (y1 - r)) <= r;
  if (px > x1 - r && py > y1 - r) return Math.hypot(px - (x1 - r), py - (y1 - r)) <= r;
  return true;
}

function paintRoundedRect(buffer, size, x0, y0, x1, y1, r, color) {
  for (let y = Math.floor(y0); y < Math.ceil(y1); y++) {
    for (let x = Math.floor(x0); x < Math.ceil(x1); x++) {
      if (insideRounded(x + 0.5, y + 0.5, x0, y0, x1, y1, r)) {
        setPixel(buffer, size, x, y, color);
      }
    }
  }
}

function paintRing(buffer, size, cx, cy, outer, thickness, color) {
  const inner = outer - thickness;
  for (let y = Math.floor(cy - outer); y <= Math.ceil(cy + outer); y++) {
    for (let x = Math.floor(cx - outer); x <= Math.ceil(cx + outer); x++) {
      const d = Math.hypot(x + 0.5 - cx, y + 0.5 - cy);
      if (d <= outer && d >= inner) setPixel(buffer, size, x, y, color);
    }
  }
}

function distanceToSegment(px, py, x1, y1, x2, y2) {
  const dx = x2 - x1;
  const dy = y2 - y1;
  const len2 = dx * dx + dy * dy;
  let t = len2 === 0 ? 0 : ((px - x1) * dx + (py - y1) * dy) / len2;
  t = Math.max(0, Math.min(1, t));
  return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
}

function paintSegment(buffer, size, x1, y1, x2, y2, width, color) {
  const half = width / 2;
  for (let y = Math.floor(Math.min(y1, y2) - half - 1); y <= Math.ceil(Math.max(y1, y2) + half + 1); y++) {
    for (let x = Math.floor(Math.min(x1, x2) - half - 1); x <= Math.ceil(Math.max(x1, x2) + half + 1); x++) {
      if (distanceToSegment(x + 0.5, y + 0.5, x1, y1, x2, y2) <= half) {
        setPixel(buffer, size, x, y, color);
      }
    }
  }
}

function paintCircle(buffer, size, cx, cy, r, color) {
  paintRing(buffer, size, cx, cy, r, r, color);
}

function downsample(high, highSize, size) {
  const out = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < SS; sy++) {
        for (let sx = 0; sx < SS; sx++) {
          const i = ((y * SS + sy) * highSize + (x * SS + sx)) * 4;
          const alpha = high[i + 3];
          r += high[i] * alpha;
          g += high[i + 1] * alpha;
          b += high[i + 2] * alpha;
          a += alpha;
        }
      }
      const o = (y * size + x) * 4;
      if (a > 0) {
        out[o] = Math.round(r / a);
        out[o + 1] = Math.round(g / a);
        out[o + 2] = Math.round(b / a);
      }
      out[o + 3] = Math.round(a / (SS * SS));
    }
  }
  return out;
}

function crc32(buffer) {
  let crc = 0xffffffff;
  for (let i = 0; i < buffer.length; i++) {
    crc ^= buffer[i];
    for (let bit = 0; bit < 8; bit++) {
      crc = crc & 1 ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const typeBuffer = Buffer.from(type, "ascii");
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])), 0);
  return Buffer.concat([length, typeBuffer, data, crc]);
}

function encodePng(width, height, rgba) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 6;

  const rowLength = width * 4 + 1;
  const raw = Buffer.alloc(rowLength * height);
  for (let y = 0; y < height; y++) {
    raw[y * rowLength] = 0;
    rgba.copy(raw, y * rowLength + 1, y * width * 4, (y + 1) * width * 4);
  }

  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", zlib.deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0))
  ]);
}

function makeIcon(size) {
  const u = size * SS;
  const buffer = makeBuffer(u);
  const background = [27, 27, 29];
  const border = [58, 58, 62];
  const white = [245, 245, 242];

  const margin = u * 0.06;
  const radius = u * 0.22;
  paintRoundedRect(buffer, u, margin, margin, u - margin, u - margin, radius, border);
  const bw = Math.max(2, u * 0.012);
  paintRoundedRect(
    buffer, u,
    margin + bw, margin + bw,
    u - margin - bw, u - margin - bw,
    Math.max(1, radius - bw),
    background
  );

  const cx = u / 2;
  const cy = u / 2;
  paintRing(buffer, u, cx, cy, u * 0.30, u * 0.045, white);

  const handWidth = u * 0.05;
  const ten = (300 * Math.PI) / 180;
  const two = (60 * Math.PI) / 180;
  paintSegment(buffer, u, cx, cy, cx + Math.sin(ten) * u * 0.15, cy - Math.cos(ten) * u * 0.15, handWidth, white);
  paintSegment(buffer, u, cx, cy, cx + Math.sin(two) * u * 0.21, cy - Math.cos(two) * u * 0.21, handWidth, white);
  paintCircle(buffer, u, cx, cy, u * 0.028, white);

  return downsample(buffer, u, size);
}

function makeStatusIcon(size) {
  const u = size * SS;
  const buffer = makeBuffer(u);
  const color = [0, 0, 0];

  const cx = u / 2;
  const cy = u / 2;
  paintRing(buffer, u, cx, cy, u * 0.36, u * 0.085, color);

  const handWidth = u * 0.095;
  const ten = (300 * Math.PI) / 180;
  const two = (60 * Math.PI) / 180;
  paintSegment(buffer, u, cx, cy, cx + Math.sin(ten) * u * 0.20, cy - Math.cos(ten) * u * 0.20, handWidth, color);
  paintSegment(buffer, u, cx, cy, cx + Math.sin(two) * u * 0.27, cy - Math.cos(two) * u * 0.27, handWidth, color);
  paintCircle(buffer, u, cx, cy, u * 0.05, color);

  return downsample(buffer, u, size);
}

const variants = [
  ["icon_16x16.png", 16],
  ["icon_16x16@2x.png", 32],
  ["icon_32x32.png", 32],
  ["icon_32x32@2x.png", 64],
  ["icon_128x128.png", 128],
  ["icon_128x128@2x.png", 256],
  ["icon_256x256.png", 256],
  ["icon_256x256@2x.png", 512],
  ["icon_512x512.png", 512],
  ["icon_512x512@2x.png", 1024]
];

for (const [name, size] of variants) {
  fs.writeFileSync(path.join(ICONSET, name), encodePng(size, size, makeIcon(size)));
}

fs.writeFileSync(path.join(RES, "StatusIcon.png"), encodePng(18, 18, makeStatusIcon(18)));
fs.writeFileSync(path.join(RES, "StatusIcon@2x.png"), encodePng(36, 36, makeStatusIcon(36)));

console.log("iconset:", ICONSET);
console.log("status icons written");
