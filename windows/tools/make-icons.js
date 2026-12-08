// 生成 Windows 图标（无第三方依赖，手动编码 PNG）
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const OUT_DIR = path.join(__dirname, "..", "app", "assets");
fs.mkdirSync(OUT_DIR, { recursive: true });

const SS = 4;

function makeBuffer(size) {
  return Buffer.alloc(size * size * 4);
}

function setPixel(buffer, size, x, y, color) {
  if (x < 0 || y < 0 || x >= size || y >= size) return;
  const index = (y * size + x) * 4;
  buffer[index] = color[0];
  buffer[index + 1] = color[1];
  buffer[index + 2] = color[2];
  buffer[index + 3] = 255;
}

function insideRounded(px, py, x0, y0, x1, y1, radius) {
  if (px < x0 || px > x1 || py < y0 || py > y1) return false;
  const corners = [
    [x0 + radius, y0 + radius],
    [x1 - radius, y0 + radius],
    [x0 + radius, y1 - radius],
    [x1 - radius, y1 - radius]
  ];
  if (px < x0 + radius && py < y0 + radius) {
    return Math.hypot(px - corners[0][0], py - corners[0][1]) <= radius;
  }
  if (px > x1 - radius && py < y0 + radius) {
    return Math.hypot(px - corners[1][0], py - corners[1][1]) <= radius;
  }
  if (px < x0 + radius && py > y1 - radius) {
    return Math.hypot(px - corners[2][0], py - corners[2][1]) <= radius;
  }
  if (px > x1 - radius && py > y1 - radius) {
    return Math.hypot(px - corners[3][0], py - corners[3][1]) <= radius;
  }
  return true;
}

function paintRoundedRect(buffer, size, x0, y0, x1, y1, radius, color) {
  for (let y = Math.floor(y0); y < Math.ceil(y1); y++) {
    for (let x = Math.floor(x0); x < Math.ceil(x1); x++) {
      if (insideRounded(x + 0.5, y + 0.5, x0, y0, x1, y1, radius)) {
        setPixel(buffer, size, x, y, color);
      }
    }
  }
}

function paintRing(buffer, size, cx, cy, outer, thickness, color) {
  const inner = outer - thickness;
  const minX = Math.floor(cx - outer);
  const maxX = Math.ceil(cx + outer);
  const minY = Math.floor(cy - outer);
  const maxY = Math.ceil(cy + outer);
  for (let y = minY; y <= maxY; y++) {
    for (let x = minX; x <= maxX; x++) {
      const distance = Math.hypot(x + 0.5 - cx, y + 0.5 - cy);
      if (distance <= outer && distance >= inner) {
        setPixel(buffer, size, x, y, color);
      }
    }
  }
}

function distanceToSegment(px, py, x1, y1, x2, y2) {
  const dx = x2 - x1;
  const dy = y2 - y1;
  const lengthSquared = dx * dx + dy * dy;
  let t = lengthSquared === 0 ? 0 : ((px - x1) * dx + (py - y1) * dy) / lengthSquared;
  t = Math.max(0, Math.min(1, t));
  return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
}

function paintSegment(buffer, size, x1, y1, x2, y2, width, color) {
  const half = width / 2;
  const minX = Math.floor(Math.min(x1, x2) - half - 1);
  const maxX = Math.ceil(Math.max(x1, x2) + half + 1);
  const minY = Math.floor(Math.min(y1, y2) - half - 1);
  const maxY = Math.ceil(Math.max(y1, y2) + half + 1);
  for (let y = minY; y <= maxY; y++) {
    for (let x = minX; x <= maxX; x++) {
      if (distanceToSegment(x + 0.5, y + 0.5, x1, y1, x2, y2) <= half) {
        setPixel(buffer, size, x, y, color);
      }
    }
  }
}

function paintCircle(buffer, size, cx, cy, radius, color) {
  paintRing(buffer, size, cx, cy, radius, radius, color);
}

function downsample(high, highSize, size) {
  const output = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let red = 0, green = 0, blue = 0, alpha = 0;
      for (let sy = 0; sy < SS; sy++) {
        for (let sx = 0; sx < SS; sx++) {
          const index = ((y * SS + sy) * highSize + (x * SS + sx)) * 4;
          const a = high[index + 3];
          red += high[index] * a;
          green += high[index + 1] * a;
          blue += high[index + 2] * a;
          alpha += a;
        }
      }
      const out = (y * size + x) * 4;
      if (alpha > 0) {
        output[out] = Math.round(red / alpha);
        output[out + 1] = Math.round(green / alpha);
        output[out + 2] = Math.round(blue / alpha);
      }
      output[out + 3] = Math.round(alpha / (SS * SS));
    }
  }
  return output;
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
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;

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
  const highSize = size * SS;
  const buffer = makeBuffer(highSize);
  const unit = highSize;

  const background = [27, 27, 29];
  const border = [58, 58, 62];
  const white = [245, 245, 242];

  const margin = unit * 0.06;
  const radius = unit * 0.22;
  paintRoundedRect(buffer, highSize, margin, margin, unit - margin, unit - margin, radius, border);
  const borderWidth = Math.max(2, unit * 0.012);
  paintRoundedRect(
    buffer, highSize,
    margin + borderWidth, margin + borderWidth,
    unit - margin - borderWidth, unit - margin - borderWidth,
    Math.max(1, radius - borderWidth),
    background
  );

  const cx = unit / 2;
  const cy = unit / 2;
  const ringRadius = unit * 0.30;
  const ringWidth = unit * 0.045;
  paintRing(buffer, highSize, cx, cy, ringRadius, ringWidth, white);

  const handWidth = unit * 0.05;
  const hourLength = unit * 0.15;
  const minuteLength = unit * 0.21;
  const tenOClock = (300 * Math.PI) / 180;
  const twoOClock = (60 * Math.PI) / 180;

  paintSegment(
    buffer, highSize,
    cx, cy,
    cx + Math.sin(tenOClock) * hourLength,
    cy - Math.cos(tenOClock) * hourLength,
    handWidth, white
  );
  paintSegment(
    buffer, highSize,
    cx, cy,
    cx + Math.sin(twoOClock) * minuteLength,
    cy - Math.cos(twoOClock) * minuteLength,
    handWidth, white
  );
  paintCircle(buffer, highSize, cx, cy, unit * 0.028, white);

  return downsample(buffer, highSize, size);
}

for (const [name, size] of [["icon.png", 256], ["tray.png", 32], ["tray@2x.png", 64]]) {
  const rgba = makeIcon(size);
  fs.writeFileSync(path.join(OUT_DIR, name), encodePng(size, size, rgba));
  console.log("wrote", path.join(OUT_DIR, name));
}
