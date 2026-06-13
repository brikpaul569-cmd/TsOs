const path = require('path');
require('dotenv').config({ path: path.resolve(__dirname, '../../../.env') });
const mongoose = require('mongoose');

const MONGODB_URI = process.env.MONGODB_URI || 'mongodb://localhost:27017/trasteos';

const userSchema = new mongoose.Schema({
  name: String,
  email: { type: String, lowercase: true, trim: true, unique: true },
  passwordHash: String,
  phone: String,
  role: String,
  vehicle: Object,
  isApproved: Boolean,
  isActiveDriver: Boolean,
  lastLocation: {
    type: { type: String, enum: ['Point'], default: 'Point' },
    coordinates: { type: [Number], default: [0, 0] },
  },
}, { timestamps: true });

const serviceSchema = new mongoose.Schema({
  userId: String,
  driverId: String,
  origin: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: [Number] },
  destination: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: [Number] },
  originAddress: String,
  destinationAddress: String,
  status: String,
  vehicleType: String,
  totalPrice: Number,
  furnitureImages: [String],
}, { timestamps: true });

const User = mongoose.model('User', userSchema);
const Service = mongoose.model('Service', serviceSchema);

async function run() {
  await mongoose.connect(MONGODB_URI, { useNewUrlParser: true, useUnifiedTopology: true });
  console.log('Connected to', MONGODB_URI);

  // Clear existing test data with care
  // await User.deleteMany({});
  // await Service.deleteMany({});

  const bcrypt = require('bcrypt');
  const saltRounds = 10;
  const driverPasswordHash = await bcrypt.hash('seed1234', saltRounds);
  const userPasswordHash = await bcrypt.hash('seed1234', saltRounds);

  const driver = await User.create({
    name: 'Conductor Prueba',
    email: 'driver1@example.com',
    passwordHash: driverPasswordHash,
    phone: '+573001234567',
    role: 'DRIVER',
    vehicle: { plate: 'ABC123', brand: 'Nissan', model: 'Urvan' },
    isApproved: true,
    isActiveDriver: true,
    lastLocation: { type: 'Point', coordinates: [-74.08175, 4.60971] },
  });

  const user = await User.create({
    name: 'Usuario Prueba',
    email: 'user1@example.com',
    passwordHash: userPasswordHash,
    phone: '+573001234568',
    role: 'USER',
    isApproved: true,
    isActiveDriver: false,
    lastLocation: { type: 'Point', coordinates: [-74.0815, 4.6095] },
  });

  const service = await Service.create({
    userId: user._id.toString(),
    origin: { type: 'Point', coordinates: [-74.08175, 4.60971] },
    destination: { type: 'Point', coordinates: [-74.07000, 4.61000] },
    originAddress: 'Origen ejemplo',
    destinationAddress: 'Destino ejemplo',
    status: 'SEARCHING',
    vehicleType: 'MEDIUM',
    totalPrice: 30000,
    furnitureImages: [],
  });

  console.log('Seed created:');
  console.log(' driverId:', driver._id.toString());
  console.log(' userId:', user._id.toString());
  console.log(' serviceId:', service._id.toString());

  await mongoose.disconnect();
  process.exit(0);
}

run().catch(err => {
  console.error(err);
  process.exit(1);
});
