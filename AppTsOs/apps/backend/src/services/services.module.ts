import { Module, forwardRef } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { ScheduleModule } from '@nestjs/schedule';
import { UsersModule } from '../users/users.module';
import { AuthModule } from '../auth/auth.module';
import { DriverLocation, DriverLocationSchema } from './schemas/driver-location.schema';
import { Service, ServiceSchema } from './schemas/service.schema';
import { ServicesGateway } from './services.gateway';
import { ServicesService } from './services.service';
import { ServicesController } from './services.controller';

@Module({
  imports: [
    ScheduleModule.forRoot(),
    MongooseModule.forFeature([
      { name: Service.name, schema: ServiceSchema },
      { name: DriverLocation.name, schema: DriverLocationSchema },
    ]),
    forwardRef(() => UsersModule),
    AuthModule,
  ],
  controllers: [ServicesController],
  providers: [ServicesService, ServicesGateway],
  exports: [ServicesService, ServicesGateway],
})
export class ServicesModule {}
