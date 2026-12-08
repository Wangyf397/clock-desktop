(function () {
  "use strict";

  const api = window.clockAPI || {
    getState: async () => ({}),
    hide: () => {},
    onState: () => {}
  };

  const stage = document.getElementById("stage");
  const content = document.getElementById("content");
  const dateEl = document.getElementById("date");
  const cardsHost = document.getElementById("cards");

  const THEMES = ["classic", "midnight", "warm"];
  const FONTS = ["system", "rounded", "mono", "serif"];

  let state = {
    showSeconds: false,
    use24Hour: true,
    fontStyle: "system",
    theme: "classic",
    drift: false
  };

  let cards = [];
  let colonEl = null;
  let layoutInfo = { mainH: 200 };
  let driftTimer = null;
  let driftPhase = 0;

  const measureCanvas = document.createElement("canvas");
  const measureCtx = measureCanvas.getContext("2d");

  function fontStack() {
    return getComputedStyle(stage).getPropertyValue("--font").trim();
  }

  function setCardFont(card, cardH) {
    const stack = fontStack();
    measureCtx.font = `700 100px ${stack}`;
    const probe = measureCtx.measureText("8");
    const inkAt100 = (probe.actualBoundingBoxAscent || 0) + (probe.actualBoundingBoxDescent || 0);
    const fontSize = inkAt100 > 0 ? (0.72 * cardH * 100) / inkAt100 : cardH;
    card.el.style.fontSize = `${fontSize}px`;

    measureCtx.font = `700 ${fontSize}px ${stack}`;
    const metrics = measureCtx.measureText("8");
    const inkAscent = metrics.actualBoundingBoxAscent || 0;
    const inkDescent = metrics.actualBoundingBoxDescent || 0;
    const fontAscent = metrics.fontBoundingBoxAscent || 0;
    const fontDescent = metrics.fontBoundingBoxDescent || 0;
    const shift = ((inkAscent - inkDescent) - (fontAscent - fontDescent)) / 2;

    card.glyphShift = shift;
    card.gt.style.transform = `translateY(${shift}px)`;
    card.gb.style.transform = `translateY(${shift}px)`;
  }

  function createCard() {
    const el = document.createElement("div");
    el.className = "card";

    const top = document.createElement("div");
    top.className = "half top";
    const bottom = document.createElement("div");
    bottom.className = "half bottom";

    const gt = document.createElement("div");
    gt.className = "glyph";
    gt.textContent = "0";
    const gb = document.createElement("div");
    gb.className = "glyph";
    gb.textContent = "0";

    top.appendChild(gt);
    bottom.appendChild(gb);

    const seam = document.createElement("div");
    seam.className = "seam";

    el.appendChild(top);
    el.appendChild(bottom);
    el.appendChild(seam);

    return { el, top, bottom, gt, gb, digit: -1, glyphShift: 0, flipToken: null };
  }

  function buildCards() {
    cardsHost.innerHTML = "";
    cards = [];
    const count = state.showSeconds ? 6 : 4;
    for (let index = 0; index < count; index++) {
      const card = createCard();
      cards.push(card);
      cardsHost.appendChild(card.el);
    }
    colonEl = document.createElement("div");
    colonEl.className = "colon";
    colonEl.innerHTML = "<i></i><i></i>";
    cardsHost.appendChild(colonEl);
  }

  function placeCard(card, x, y, width, height, radius) {
    card.el.style.left = `${x}px`;
    card.el.style.top = `${y}px`;
    card.el.style.width = `${width}px`;
    card.el.style.height = `${height}px`;
    card.el.style.setProperty("--radius", `${radius}px`);
    setCardFont(card, height);
  }

  function layout() {
    const width = window.innerWidth;
    const height = window.innerHeight;
    if (width < 10 || height < 10 || !cards.length) return;

    const hasSeconds = !!state.showSeconds;
    const units = hasSeconds ? 5.327 : 4.16;
    const target = width * (hasSeconds ? 0.66 : 0.62);
    const mainH = Math.max(24, Math.min(target / units, height * 0.34));
    const mainW = mainH * 0.95;
    const gapSmall = mainH * 0.04;
    const gapColon = mainH * 0.06;
    const colonW = mainH * 0.16;
    const secondH = mainH * 0.55;
    const secondW = secondH * 0.95;
    const gapSeconds = mainH * 0.1;
    const gapSecondsSmall = secondH * 0.04;
    const mainGroupW = 4 * mainW + 2 * gapSmall + 2 * gapColon + colonW;
    const totalW = mainGroupW + (hasSeconds ? gapSeconds + 2 * secondW + gapSecondsSmall : 0);
    const originX = (width - totalW) / 2;
    const mainY = height * 0.53 - mainH / 2;
    const radius = mainH * 0.04;

    const x0 = originX;
    const x1 = x0 + mainW + gapSmall;
    const colonX = x1 + mainW + gapColon;
    const x2 = colonX + colonW + gapColon;
    const x3 = x2 + mainW + gapSmall;
    const mainX = [x0, x1, x2, x3];

    for (let index = 0; index < 4; index++) {
      const card = cards[index];
      if (card) placeCard(card, mainX[index], mainY, mainW, mainH, radius);
    }

    if (colonEl) {
      colonEl.style.left = `${colonX}px`;
      colonEl.style.top = `${mainY}px`;
      colonEl.style.width = `${colonW}px`;
      colonEl.style.height = `${mainH}px`;
      colonEl.style.setProperty("--dot", `${mainH * 0.075}px`);
      colonEl.style.setProperty("--spacing", `${mainH * 0.17}px`);
    }

    if (hasSeconds) {
      const sx0 = x3 + mainW + gapSeconds;
      const sx1 = sx0 + secondW + gapSecondsSmall;
      [sx0, sx1].forEach((x, index) => {
        const card = cards[4 + index];
        if (card) placeCard(card, x, mainY, secondW, secondH, secondH * 0.04);
      });
    }

    dateEl.style.left = `${originX + mainGroupW / 2}px`;
    dateEl.style.top = `${mainY - mainH * 0.16}px`;
    dateEl.style.fontSize = `${mainH * 0.075}px`;

    layoutInfo = { mainH };
    updateDriftTransform();
  }

  function formatDate(date) {
    const weekdays = ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"];
    return `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日 ${weekdays[date.getDay()]}`;
  }

  function snapDigit(card, value) {
    card.flipToken = null;
    card.digit = value;
    card.gt.textContent = String(value);
    card.gb.textContent = String(value);
    card.el.querySelectorAll(".flap").forEach((node) => node.remove());
  }

  function makeFlap(card, digit, half) {
    const flap = document.createElement("div");
    flap.className = `flap ${half}`;
    if (half === "bottom") flap.style.transform = "rotateX(90deg)";

    const glyph = document.createElement("div");
    glyph.className = "glyph";
    glyph.textContent = String(digit);
    glyph.style.transform = `translateY(${card.glyphShift || 0}px)`;

    const shade = document.createElement("div");
    shade.className = "shade";

    flap.appendChild(glyph);
    flap.appendChild(shade);
    return flap;
  }

  function flipCard(card, value) {
    const oldDigit = card.digit;
    if (oldDigit === value) return;

    card.digit = value;
    card.gt.textContent = String(value);
    card.el.querySelectorAll(".flap").forEach((node) => node.remove());

    const token = {};
    card.flipToken = token;

    const topFlap = makeFlap(card, oldDigit, "top");
    const bottomFlap = makeFlap(card, value, "bottom");
    card.el.appendChild(topFlap);
    card.el.appendChild(bottomFlap);

    void topFlap.offsetHeight;

    requestAnimationFrame(() => {
      if (card.flipToken !== token) return;
      topFlap.style.transform = "rotateX(-90deg)";
      topFlap.querySelector(".shade").style.opacity = "0.55";
    });

    setTimeout(() => {
      if (card.flipToken !== token) return;
      bottomFlap.style.transform = "rotateX(0deg)";
      bottomFlap.querySelector(".shade").style.opacity = "0";
    }, 140);

    setTimeout(() => {
      if (card.flipToken !== token) return;
      card.gb.textContent = String(value);
      topFlap.remove();
      bottomFlap.remove();
      card.flipToken = null;
    }, 400);
  }

  function updateClock(force) {
    if (!cards.length) return;

    const now = new Date();
    const rawHour = now.getHours();
    const minute = now.getMinutes();
    const second = now.getSeconds();
    let hour = rawHour;
    if (!state.use24Hour) {
      hour = rawHour % 12;
      if (hour === 0) hour = 12;
    }

    const values = [
      Math.floor(hour / 10), hour % 10,
      Math.floor(minute / 10), minute % 10
    ];
    if (state.showSeconds) {
      values.push(Math.floor(second / 10), second % 10);
    }

    values.forEach((value, index) => {
      const card = cards[index];
      if (!card || card.digit === value) return;
      if (force || card.digit < 0) snapDigit(card, value);
      else flipCard(card, value);
    });

    const meridiem = state.use24Hour ? "" : (rawHour < 12 ? "AM" : "PM");
    const text = meridiem ? `${formatDate(now)}  ${meridiem}` : formatDate(now);
    if (dateEl.textContent !== text) dateEl.textContent = text;
  }

  function updateDriftTransform() {
    if (!state.drift) {
      content.style.transform = "";
      return;
    }
    const amplitude = Math.min(3, (layoutInfo.mainH || 200) * 0.012);
    const dx = Math.sin(driftPhase) * amplitude;
    const dy = Math.cos(driftPhase * 0.77) * amplitude * 0.7;
    content.style.transform = `translate(${dx}px, ${dy}px)`;
  }

  function updateDrift() {
    if (state.drift) {
      if (!driftTimer) {
        driftTimer = setInterval(() => {
          driftPhase += 0.37;
          updateDriftTransform();
        }, 2000);
      }
    } else if (driftTimer) {
      clearInterval(driftTimer);
      driftTimer = null;
      content.style.transform = "";
    }
  }

  function applyState(next) {
    next = next || {};
    const previousSeconds = state.showSeconds;

    state = { ...state, ...next };
    if (!THEMES.includes(state.theme)) state.theme = "classic";
    if (!FONTS.includes(state.fontStyle)) state.fontStyle = "system";

    for (const theme of THEMES) {
      stage.classList.toggle(`theme-${theme}`, state.theme === theme);
    }
    for (const font of FONTS) {
      stage.classList.toggle(`font-${font}`, state.fontStyle === font);
    }

    if (state.showSeconds !== previousSeconds || cards.length === 0) {
      buildCards();
    }
    layout();
    updateClock(true);
    updateDrift();
  }

  (async function start() {
    try {
      applyState(await api.getState());
    } catch (error) {
      applyState({});
    }

    api.onState((next) => applyState(next));

    setInterval(() => updateClock(false), 250);
    window.addEventListener("resize", layout);
    document.addEventListener("mousedown", () => api.hide());
    document.addEventListener("contextmenu", (event) => event.preventDefault());
  })();
})();
