import { Module, forwardRef } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { User, UserSchema } from './schemas/user.schema';
import { FileStorage } from '../storage/file-storage';
import { UsersService } from './users.service';
import { UsersController } from './users.controller';
import { AccountController } from './account.controller';
import { AccountService } from './account.service';
import { Service as Trip, ServiceSchema } from '../services/schemas/service.schema';
import { ServicesModule } from '../services/services.module';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: User.name, schema: UserSchema },
      { name: Trip.name, schema: ServiceSchema }
    ]),
    forwardRef(() => ServicesModule),
  ],
  controllers: [UsersController, AccountController],
  providers: [FileStorage, UsersService, AccountService],
  exports: [MongooseModule, FileStorage, UsersService]
})
export class UsersModule {}
