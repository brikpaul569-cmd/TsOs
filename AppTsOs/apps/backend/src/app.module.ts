import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { MongooseModule } from '@nestjs/mongoose';
import { UsersModule } from './users/users.module';
import { ServicesModule } from './services/services.module';
import { AuthModule } from './auth/auth.module';
import { MapsModule } from './maps/maps.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      envFilePath: '../../.env',
    }),
    MongooseModule.forRootAsync({
      imports: [ConfigModule],
      useFactory: async (configService: ConfigService) => ({
        uri: configService.get<string>('MONGODB_URI'),
        // Permite que Nest arranque aunque MongoDB Atlas no sea accesible aún.
        // La conexión se establece cuando realmente se usa el modelo.
        lazyConnection: true,
      }),
      inject: [ConfigService],
    }),
    UsersModule,
    ServicesModule,
    AuthModule,
    MapsModule,
  ],
})
export class AppModule {}
