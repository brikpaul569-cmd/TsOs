import { Controller, Get, Put, Patch, UseGuards, Body, UseInterceptors, UploadedFiles, Post, Query } from '@nestjs/common';
import * as multer from 'multer';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { UsersService } from './users.service';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { UpdateAvailabilityDto } from './dto/update-availability.dto';
import { FilesInterceptor } from '@nestjs/platform-express';
import { ServicesService } from '../services/services.service';

@Controller('drivers')
@UseGuards(JwtAuthGuard)
export class UsersController {
  constructor(
    private usersService: UsersService,
    private servicesService: ServicesService,
  ) {}

  @Get('me')
  async getMe(@CurrentUser() user: AuthenticatedUser) {
    return this.usersService.getDriverProfile(user.userId);
  }

  @Put('me')
  async updateMe(@CurrentUser() user: AuthenticatedUser, @Body() dto: UpdateDriverDto) {
    return this.usersService.updateDriverProfile(user.userId, dto);
  }

  @Patch('me/availability')
  async setAvailability(
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: UpdateAvailabilityDto,
  ) {
    return this.servicesService.setDriverAvailability(user.userId, dto.available);
  }

  @Post('me/documents')
  @UseInterceptors(FilesInterceptor('files', 5, { storage: multer.memoryStorage() }))
  async uploadDocuments(@CurrentUser() user: AuthenticatedUser, @UploadedFiles() files: Express.Multer.File[]) {
    return this.usersService.addDocuments(user.userId, files || []);
  }

  @Get('me/history')
  async getHistory(@CurrentUser() user: AuthenticatedUser, @Query('limit') limit?: string) {
    const l = Math.min(100, Number(limit) || 20);
    return this.usersService.getDriverHistory(user.userId, l);
  }
}

