const path = require('path');
const mongoose = require('mongoose');
const dotenv = require('dotenv');

dotenv.config({ path: path.resolve(__dirname, '../../../.env') });

const MONGODB_URI = process.env.MONGODB_URI || 'mongodb://localhost:27017/trasteos';

const serviceSchema = new mongoose.Schema({
  status: String,
}, { strict: false });

const Service = mongoose.model('Service', serviceSchema);

const statusMap = {
  PENDING: 'CREATED',
  SEARCHING: 'SEARCHING_DRIVER',
  ASSIGNED: 'DRIVER_ASSIGNED',
  ON_WAY: 'DRIVER_ACCEPTED',
  ARRIVED: 'DRIVER_ARRIVED',
  DELIVERED: 'UNLOADING',
  COMPLETED: 'COMPLETED',
  CANCELLED: 'CANCELLED',
};

async function run() {
  await mongoose.connect(MONGODB_URI, { useNewUrlParser: true, useUnifiedTopology: true });
  console.log('[Migration] Connected to', MONGODB_URI);

  const legacyStatuses = Object.keys(statusMap);
  const services = await Service.find({ status: { $in: legacyStatuses } }).lean();

  if (!services.length) {
    console.log('[Migration] No services found with legacy statuses. Nothing to migrate.');
    await mongoose.disconnect();
    process.exit(0);
  }

  const bulkOps = services.map((service) => {
    const nextStatus = statusMap[service.status];
    return {
      updateOne: {
        filter: { _id: service._id },
        update: { $set: { status: nextStatus } },
      },
    };
  });

  const result = await Service.bulkWrite(bulkOps);
  console.log('[Migration] Migrated service statuses for', result.modifiedCount, 'documents.');
  console.log('[Migration] Legacy status counts:');

  for (const status of legacyStatuses) {
    const count = services.filter((service) => service.status === status).length;
    if (count > 0) {
      console.log(`  - ${status} -> ${statusMap[status]}: ${count}`);
    }
  }

  await mongoose.disconnect();
  process.exit(0);
}

run().catch((error) => {
  console.error('[Migration] Failed:', error);
  process.exit(1);
});
