// A single offline window showing the fixture page. It never turns on
// accessibility itself: the lab does that from outside, the way an
// assistive app would. Truth and state are written to the given folder.
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');
const out = process.argv[process.argv.length - 1];
app.setName('CensusFixture');
app.whenReady().then(() => {
  if (app.dock) app.dock.hide();
  const win = new BrowserWindow({ x: 60, y: 80, width: 760, height: 660, show: false, title: 'census', webPreferences: { backgroundThrottling: false } });
  win.loadFile(path.join(__dirname, '..', 'page.html'), process.argv.includes('--stress') ? { hash: 'stress' } : {});
  win.webContents.on('did-finish-load', async () => {
    win.showInactive();
    await new Promise(r => setTimeout(r, 600));
    const write = async () => {
      if (win.isDestroyed()) return;
      const truth = await win.webContents.executeJavaScript('censusTruth()');
      if (win.isDestroyed()) return;
      const b = win.getContentBounds();
      truth.origin = [b.x, b.y];
      truth.window = win.getBounds();
      truth.pid = process.pid;
      truth.accessibility = app.accessibilitySupportEnabled;
      truth.features = app.getAccessibilitySupportFeatures ? app.getAccessibilitySupportFeatures() : null;
      truth.at = Date.now();
      truth.ticks = await win.webContents.executeJavaScript('window.censusTicks || 0');
      truth.memory = app.getAppMetrics().map(m => ({ type: m.type, kb: m.memory.workingSetSize, cpu: m.cpu.cumulativeCPUUsage || 0 }));
      fs.writeFileSync(path.join(out, 'truth.json.tmp'), JSON.stringify(truth));
      fs.renameSync(path.join(out, 'truth.json.tmp'), path.join(out, 'truth.json'));
    };
    await write();
    setInterval(() => write().catch(() => {}), 200);
  });
});
app.on('window-all-closed', () => app.quit());
