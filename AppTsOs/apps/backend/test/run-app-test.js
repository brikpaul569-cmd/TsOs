/**
 * Runs the Flutter app's full-trip test against this server, with a database that only exists
 * while it runs: nothing reaches the one configured in .env.
 *
 * Usage, from AppTsOs: npm run test:app
 */
const fs = require('fs');
const net = require('net');
const os = require('os');
const path = require('path');
const { spawn, spawnSync } = require('child_process');
const { MongoMemoryServer } = require('mongodb-memory-server');

const backend = path.resolve(__dirname, '..');
const app = path.resolve(backend, '../../../trasteos_express_frontend');

/** A port nobody uses, so the test can never reach another server and its database. */
function freePort() {
  return new Promise((resolve, reject) => {
    const probe = net.createServer().once('error', reject);
    probe.listen(0, () => {
      const { port } = probe.address();
      probe.close(() => resolve(String(port)));
    });
  });
}

async function run() {
  const PORT = await freePort();
  const mongo = await MongoMemoryServer.create();
  // The server leaves the uploaded photos where it runs.
  const files = fs.mkdtempSync(path.join(os.tmpdir(), 'trasteos-server-'));
  let server;
  try {
    // These win over the .env file.
    const env = {
      ...process.env,
      PORT,
      MONGODB_URI: mongo.getUri('trasteos-app-test'),
      JWT_SECRET: 'app-test-secret',
      GOOGLE_MAPS_API_KEY: '',
      AWS_S3_BUCKET: '',
      ADMIN_EMAIL: 'admin@example.invalid',
      ADMIN_PASSWORD: 'Prueba-local-1',
    };
    const admin = spawnSync(process.execPath, ['scripts/create-admin.js'], { cwd: backend, env, stdio: 'inherit' });
    if (admin.status !== 0) return 1;

    server = spawn(process.execPath, [path.join(backend, 'dist/main')], { cwd: files, env, stdio: ['ignore', 'ignore', 'inherit'] });
    for (let i = 0; ; i += 1) {
      const ready = await fetch(`http://127.0.0.1:${PORT}/health`).then((r) => r.ok, () => false);
      if (i === 60 || server.exitCode !== null) throw new Error('The server did not start');
      if (ready) break;
      await new Promise((r) => setTimeout(r, 500));
    }

    const defines = [`--dart-define=API_BASE_URL=http://127.0.0.1:${PORT}`];
    if (process.env.SHOTS) defines.push(`--dart-define=SHOTS=${process.env.SHOTS}`);
    if (process.env.FONTS) defines.push(`--dart-define=FONTS=${process.env.FONTS}`);
    // A shell is needed on Windows, where flutter is a .bat file.
    const test = spawn('flutter', ['test', ...defines, 'test_app/full_trip_test.dart'], {
      cwd: app, stdio: 'inherit', shell: process.platform === 'win32',
    });
    return await new Promise((resolve, reject) => {
      test.on('error', reject);
      test.on('exit', (code) => resolve(code ?? 1));
    });
  } finally {
    if (server?.exitCode === null && server.signalCode === null) {
      server.kill();
      await new Promise((resolve) => server.once('exit', resolve));
    }
    fs.rmSync(files, { recursive: true, force: true });
    await mongo.stop();
  }
}

run().then((code) => { process.exitCode = code; }, (err) => {
  console.error(err.message);
  process.exitCode = 1;
});
