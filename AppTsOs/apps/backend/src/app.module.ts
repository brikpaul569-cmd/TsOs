import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { MongooseModule } from '@nestjs/mongoose';
import { UsersModule } from './users/users.module';
import { ServicesModule } from './services/services.module';
import { AuthModule } from './auth/auth.module';
import { MapsModule } from './maps/maps.module';
import { HealthController } from './health.controller';
import { ThrottlerModule } from '@nestjs/throttler';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      envFilePath: '../../.env',
    }),
    MongooseModule.forRootAsync({
      imports: [ConfigModule],
      useFactory: async (configService: ConfigService) => ({
        uri: configService.getOrThrow<string>('MONGODB_URI'),
        // Permite que Nest arranque aunque MongoDB Atlas no sea accesible aún.
        // La conexión se establece cuando realmente se usa el modelo.
        lazyConnection: true,
      }),
      inject: [ConfigService],
    }),
    // Applied only where ThrottlerGuard is used (credential endpoints).
    ThrottlerModule.forRoot([{ ttl: 60_000, limit: 20 }]),
    UsersModule,
    ServicesModule,
    AuthModule,
    MapsModule,
  ],
  controllers: [HealthController],
})
export class AppModule {}
