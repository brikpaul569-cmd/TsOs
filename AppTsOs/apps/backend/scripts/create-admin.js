/**
 * Creates the first admin, or promotes an existing account. Admins cannot be
 * created through the API on purpose.
 *
 * Usage: ADMIN_EMAIL=... ADMIN_PASSWORD=... npm run create-admin -w @trasteos/backend
 */
const path = require('path');
require('dotenv').config({ path: path.resolve(__dirname, '../../../.env') });
const mongoose = require('mongoose');
const bcrypt = require('bcrypt');

async function run() {
  const { MONGODB_URI, ADMIN_PASSWORD } = process.env;
  const email = (process.env.ADMIN_EMAIL || '').trim().toLowerCase();
  if (!MONGODB_URI) throw new Error('MONGODB_URI is not configured');
  if (!email || !ADMIN_PASSWORD || ADMIN_PASSWORD.length < 12) {
    throw new Error('ADMIN_EMAIL and ADMIN_PASSWORD (12+ characters) are required');
  }

  await mongoose.connect(MONGODB_URI);
  const now = new Date();
  await mongoose.connection.collection('users').updateOne(
    { email },
    {
      $set: { role: 'ADMIN', passwordHash: await bcrypt.hash(ADMIN_PASSWORD, 12), updatedAt: now },
      $setOnInsert: {
        name: 'Admin',
        phone: process.env.ADMIN_PHONE || '+570000000000',
        available: false,
        isApproved: false,
        isActiveDriver: false,
        rating: 0,
        documents: [],
        lastLocation: { type: 'Point', coordinates: [0, 0] },
        createdAt: now,
      },
    },
    { upsert: true },
  );
  console.log(`Admin ready: ${email}`);
}

run()
  .catch((err) => {
    console.error('create-admin failed:', err.message);
    process.exitCode = 1;
  })
  .finally(() => mongoose.disconnect());
