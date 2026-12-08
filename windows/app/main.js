const {
  app, BrowserWindow, Tray, Menu, ipcMain,
  screen, powerMonitor, powerSaveBlocker, nativeImage
} = require('electron');
const path = require('path');
const fs = require('fs');

const IS_WIN = process.platform === 'win32';
const IS_MAC = process.platform === 'darwin';

const DEFAULTS = {
  alwaysOn: true,
  idleMinutes: 0,
  displayId: null,
  showSeconds: false,
  use24Hour: true,
  fontStyle: 'system',
  theme: 'classic',
  drift: false,
  preventSleep: false
};

const FONT_LABELS = { system: '系统', rounded: '圆体', mono: '等宽', serif: '衬线' };
const THEME_LABELS = { classic: '经典黑', midnight: '午夜蓝', warm: '暖夜' };

let settings = { ...DEFAULTS };
let win = null;
let tray = null;
let sleepBlockerId = null;

function settingsFile() {
  return path.join(app.getPath('userData'), 'settings.json');
}

function loadSettings() {
  try {
    Object.assign(settings, JSON.parse(fs.readFileSync(settingsFile(), 'utf8')));
  } catch (error) {
    // 首次运行没有配置文件
  }
  // 开发预览用：CLOCK_PREVIEW='{"showSeconds":true}'
  if (process.env.CLOCK_PREVIEW) {
    try { Object.assign(settings, JSON.parse(process.env.CLOCK_PREVIEW)); } catch (error) {}
  }
}

function saveSettings() {
  try {
    fs.mkdirSync(path.dirname(settingsFile()), { recursive: true });
    fs.writeFileSync(settingsFile(), JSON.stringify(settings, null, 2));
  } catch (error) {}
}

function publicState() {
  return {
    showSeconds: !!settings.showSeconds,
    use24Hour: !!settings.use24Hour,
    fontStyle: settings.fontStyle,
    theme: settings.theme,
    drift: !!settings.drift
  };
}

function createWindow() {
  win = new BrowserWindow({
    width: 900,
    height: 600,
    show: false,
    frame: false,
    resizable: true,
    fullscreenable: true,
    skipTaskbar: true,
    hasShadow: false,
    backgroundColor: '#000000',
    minimizable: false,
    maximizable: false,
    icon: path.join(__dirname, 'assets', 'icon.png'),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false
    }
  });

  win.loadFile(path.join(__dirname, 'renderer', 'index.html'));

  win.webContents.on('before-input-event', (event, input) => {
    if (input.type === 'keyDown' && input.key === 'Escape') {
      hideClock(true);
    }
  });

  win.on('closed', () => { win = null; });
}

// MARK: - 屏幕

function targetDisplay() {
  const displays = screen.getAllDisplays();
  if (settings.displayId !== null && settings.displayId !== undefined) {
    const match = displays.find((item) => String(item.id) === String(settings.displayId));
    if (match) return match;
  }
  const primary = screen.getPrimaryDisplay();
  return displays.find((item) => item.id !== primary.id) || primary;
}

function displayLabel(display, index) {
  const primary = screen.getPrimaryDisplay();
  const name = display.label || '显示器';
  const size = `${Math.round(display.size.width)}×${Math.round(display.size.height)}`;
  return `${index + 1}. ${name}  ${size}${display.id === primary.id ? '（主屏）' : ''}`;
}

// MARK: - 显示 / 隐藏

function showClock() {
  if (!win) createWindow();
  const display = targetDisplay();

  if (IS_WIN && win.isFullScreen()) win.setFullScreen(false);
  win.setBounds(display.bounds);

  if (!IS_WIN) {
    win.setAlwaysOnTop(true, 'screen-saver');
    if (IS_MAC) win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  }

  win.showInactive();
  if (IS_WIN) win.setFullScreen(true);

  win.webContents.send('state', publicState());
  updateSleepBlocker();
  refreshMenu();
}

function hideClock() {
  if (!win) return;
  if (IS_WIN && win.isFullScreen()) win.setFullScreen(false);
  win.hide();
  updateSleepBlocker();
  refreshMenu();
}

function updateSleepBlocker() {
  const needed = !!settings.preventSleep && win && win.isVisible();
  if (needed && sleepBlockerId === null) {
    sleepBlockerId = powerSaveBlocker.start('prevent-display-sleep');
  } else if (!needed && sleepBlockerId !== null) {
    powerSaveBlocker.stop(sleepBlockerId);
    sleepBlockerId = null;
  }
}

// MARK: - 状态同步

function pushState() {
  if (win && !win.isDestroyed()) {
    win.webContents.send('state', publicState());
  }
}

// MARK: - 托盘

function createTray() {
  const icon = nativeImage.createFromPath(path.join(__dirname, 'assets', 'tray.png'));
  tray = new Tray(icon);
  tray.setToolTip('Clock Desktop');
  refreshMenu();

  if (IS_WIN) {
    tray.on('click', () => showClock());
    tray.on('double-click', () => showClock());
  }
}

function refreshMenu() {
  if (!tray) return;
  tray.setContextMenu(Menu.buildFromTemplate(buildMenuTemplate()));
}

function buildMenuTemplate() {
  const visible = !!win && win.isVisible();
  const displays = screen.getAllDisplays();
  const idleOptions = [0, 1, 3, 5, 10, 15, 30];

  return [
    {
      label: visible ? '隐藏时钟' : '显示时钟',
      click: () => { visible ? hideClock() : showClock(); }
    },
    { type: 'separator' },
    {
      label: '启动时自动显示',
      type: 'checkbox',
      checked: !!settings.alwaysOn,
      click: (item) => { settings.alwaysOn = item.checked; saveSettings(); }
    },
    {
      label: '空闲触发',
      submenu: idleOptions.map((minutes) => ({
        label: minutes === 0 ? '关闭' : `${minutes} 分钟`,
        type: 'radio',
        checked: settings.idleMinutes === minutes,
        click: () => setIdle(minutes)
      }))
    },
    {
      label: '显示屏幕',
      submenu: [
        {
          label: '自动选择副屏',
          type: 'radio',
          checked: settings.displayId === null || settings.displayId === undefined,
          click: () => setDisplay(null)
        },
        { type: 'separator' },
        ...displays.map((display, index) => ({
          label: displayLabel(display, index),
          type: 'radio',
          checked: String(settings.displayId) === String(display.id),
          click: () => setDisplay(display.id)
        }))
      ]
    },
    { type: 'separator' },
    {
      label: '显示秒',
      type: 'checkbox',
      checked: !!settings.showSeconds,
      click: (item) => { settings.showSeconds = item.checked; saveSettings(); pushState(); }
    },
    {
      label: '12 小时制',
      type: 'checkbox',
      checked: !settings.use24Hour,
      click: (item) => { settings.use24Hour = !item.checked; saveSettings(); pushState(); }
    },
    {
      label: '字体',
      submenu: Object.keys(FONT_LABELS).map((key) => ({
        label: FONT_LABELS[key],
        type: 'radio',
        checked: settings.fontStyle === key,
        click: () => setFont(key)
      }))
    },
    {
      label: '主题',
      submenu: Object.keys(THEME_LABELS).map((key) => ({
        label: THEME_LABELS[key],
        type: 'radio',
        checked: settings.theme === key,
        click: () => setTheme(key)
      }))
    },
    { type: 'separator' },
    {
      label: '防烧屏漂移',
      type: 'checkbox',
      checked: !!settings.drift,
      click: (item) => { settings.drift = item.checked; saveSettings(); pushState(); }
    },
    {
      label: '显示时防止屏幕休眠',
      type: 'checkbox',
      checked: !!settings.preventSleep,
      click: (item) => { settings.preventSleep = item.checked; saveSettings(); updateSleepBlocker(); }
    },
    { type: 'separator' },
    { label: '退出', click: () => app.quit() }
  ];
}

function setIdle(minutes) {
  settings.idleMinutes = minutes;
  saveSettings();
  refreshMenu();
  if (minutes > 0 && (!win || !win.isVisible())) {
    if (powerMonitor.getSystemIdleTime() >= minutes * 60) showClock();
  }
}

function setDisplay(id) {
  settings.displayId = id;
  saveSettings();
  refreshMenu();
  if (win && win.isVisible()) showClock();
}

function setFont(font) {
  settings.fontStyle = font;
  saveSettings();
  refreshMenu();
  pushState();
}

function setTheme(theme) {
  settings.theme = theme;
  saveSettings();
  refreshMenu();
  pushState();
}

// MARK: - 空闲检测

function startIdleLoop() {
  setInterval(() => {
    if (!settings.idleMinutes || !win) return;
    const idle = powerMonitor.getSystemIdleTime();
    const visible = win.isVisible();
    if (idle >= settings.idleMinutes * 60) {
      if (!visible) showClock();
    } else if (visible) {
      hideClock();
    }
  }, 1000);
}

// MARK: - 启动

const gotLock = app.requestSingleInstanceLock();

if (!gotLock) {
  app.quit();
} else {
  app.on('second-instance', () => showClock());
  app.on('activate', () => showClock());
  app.on('window-all-closed', () => { /* 常驻托盘 */ });
  app.on('before-quit', () => {
    if (sleepBlockerId !== null) {
      powerSaveBlocker.stop(sleepBlockerId);
      sleepBlockerId = null;
    }
  });

  app.whenReady().then(() => {
    loadSettings();
    createWindow();
    createTray();
    startIdleLoop();

    ipcMain.handle('get-state', () => publicState());
    ipcMain.on('hide-clock', () => hideClock());

    for (const eventName of ['display-added', 'display-removed', 'display-metrics-changed']) {
      screen.on(eventName, () => {
        refreshMenu();
        if (win && win.isVisible()) showClock();
      });
    }

    if (settings.alwaysOn) showClock();
  });
}
