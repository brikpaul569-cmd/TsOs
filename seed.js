/**
 * seed.js — Crea usuarios de prueba en la base de datos de Trasteos Express.
 *
 * Usuarios generados:
 *  - cliente1@trasteos.com   (Cliente)
 *  - cliente2@trasteos.com   (Cliente)
 *  - conductor1@trasteos.com (Conductor — Camioneta)
 *  - conductor2@trasteos.com (Conductor — Van)
 *
 * Uso: node seed.js  (con el backend corriendo en localhost:3000)
 */
const http = require('http');

const PORT = 3000;
const HOST = '127.0.0.1';

// ─── Utilidad HTTP ────────────────────────────────────────────────────────────
const makeRequest = (path, method, body) => {
  return new Promise((resolve, reject) => {
    const data = JSON.stringify(body);
    const options = {
      hostname: HOST,
      port: PORT,
      path,
      method,
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(data),
      },
    };

    const req = http.request(options, (res) => {
      let responseBody = '';
      res.on('data', (chunk) => { responseBody += chunk; });
      res.on('end', () => {
        try {
          const parsed = JSON.parse(responseBody);
          if (res.statusCode >= 200 && res.statusCode < 300) {
            resolve(parsed);
          } else {
            reject(new Error(`HTTP ${res.statusCode}: ${parsed.message ?? responseBody}`));
          }
        } catch {
          reject(new Error(`Parse error. Status: ${res.statusCode}. Body: ${responseBody}`));
        }
      });
    });

    req.on('error', reject);
    req.write(data);
    req.end();
  });
};

// ─── Datos de prueba ──────────────────────────────────────────────────────────

const CLIENTES = [
  {
    name: 'Ana García López',
    email: 'cliente1@trasteos.com',
    password: 'Password123!',
    phone: '+573001112233',
  },
  {
    name: 'Carlos Rodríguez Pérez',
    email: 'cliente2@trasteos.com',
    password: 'Password123!',
    phone: '+573004445566',
  },
];

const CONDUCTORES = [
  {
    name: 'José Martínez Vargas',
    email: 'conductor1@trasteos.com',
    password: 'Password123!',
    phone: '+573109876543',
    vehicle: {
      plate: 'ABC123',
      brand: 'Chevrolet',
      model: 'NHR',
    },
    vehicleType: 'CAMIONETA',
    vehicleColor: '#FFFFFF',
    cargoCapacity: 1500,
  },
  {
    name: 'Luis Fernando Díaz',
    email: 'conductor2@trasteos.com',
    password: 'Password123!',
    phone: '+573205554433',
    vehicle: {
      plate: 'XYZ789',
      brand: 'Nissan',
      model: 'Urvan',
    },
    vehicleType: 'FURGON',
    vehicleColor: '#C0C0C0',
    cargoCapacity: 2000,
  },
];

// ─── Seed ─────────────────────────────────────────────────────────────────────

async function seed() {
  console.log('\n╔══════════════════════════════════════╗');
  console.log('║   TRASTEOS EXPRESS — DB SEED v2.0    ║');
  console.log('╚══════════════════════════════════════╝\n');

  let ok = 0;
  let skipped = 0;

  // Crear clientes
  console.log('── Clientes ─────────────────────────────');
  for (const cliente of CLIENTES) {
    try {
      const res = await makeRequest('/auth/register', 'POST', cliente);
      console.log(`  ✅ Creado: ${res.user?.email ?? cliente.email}`);
      ok++;
    } catch (e) {
      if (e.message.includes('409') || e.message.toLowerCase().includes('already')) {
        console.log(`  ⚠️  Ya existe: ${cliente.email}`);
        skipped++;
      } else {
        console.error(`  ❌ Error con ${cliente.email}: ${e.message}`);
      }
    }
  }

  // Crear conductores
  console.log('\n── Conductores ──────────────────────────');
  for (const conductor of CONDUCTORES) {
    try {
      const res = await makeRequest('/auth/register-driver', 'POST', conductor);
      console.log(`  ✅ Creado: ${res.user?.email ?? conductor.email} (${conductor.vehicleType})`);
      ok++;
    } catch (e) {
      if (e.message.includes('409') || e.message.toLowerCase().includes('already')) {
        console.log(`  ⚠️  Ya existe: ${conductor.email}`);
        skipped++;
      } else {
        console.error(`  ❌ Error con ${conductor.email}: ${e.message}`);
      }
    }
  }

  // Resumen
  console.log('\n╔══════════════════════════════════════╗');
  console.log(`║  Creados: ${String(ok).padEnd(3)} | Existentes: ${String(skipped).padEnd(3)}       ║`);
  console.log('╠══════════════════════════════════════╣');
  console.log('║  CREDENCIALES DE PRUEBA:             ║');
  console.log('║                                      ║');
  console.log('║  CLIENTES                            ║');
  console.log('║  cliente1@trasteos.com               ║');
  console.log('║  cliente2@trasteos.com               ║');
  console.log('║  Pass: Password123!                  ║');
  console.log('║                                      ║');
  console.log('║  CONDUCTORES                         ║');
  console.log('║  conductor1@trasteos.com (CAMIONETA) ║');
  console.log('║  conductor2@trasteos.com (FURGON)    ║');
  console.log('║  Pass: Password123!                  ║');
  console.log('╚══════════════════════════════════════╝\n');
}

seed().catch((err) => {
  console.error('\n💥 Error fatal:', err.message);
  console.error('Asegúrate de que el backend está corriendo en localhost:3000\n');
  process.exit(1);
});
