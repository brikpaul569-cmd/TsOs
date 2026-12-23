import { Controller, Get, Put, Patch, UseGuards, Body, UseInterceptors, UploadedFiles, Post, Query, Param, BadRequestException, UploadedFile, ParseEnumPipe, StreamableFile, Header } from '@nestjs/common';
import * as multer from 'multer';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { UsersService } from './users.service';
import { UpdateDriverDto } from './dto/update-driver.dto';
import { UpdateAvailabilityDto } from './dto/update-availability.dto';
import { UpdateApprovalDto } from './dto/update-approval.dto';
import { ChangeVehicleDto } from './dto/change-vehicle.dto';
import { ReviewDocumentDto } from './dto/review-document.dto';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { DocumentKind, UserRole } from '@trasteos/shared';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { FileInterceptor, FilesInterceptor } from '@nestjs/platform-express';
import { ServicesService } from '../services/services.service';
import { MAX_PHOTO_BYTES } from '../storage/file-storage';

const DOCUMENT_TYPES = ['image/jpeg', 'image/png', 'application/pdf'];

@ApiTags('drivers')
@ApiBearerAuth('access-token')
@Controller('drivers')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.DRIVER)
export class UsersController {
  constructor(
    private usersService: UsersService,
    private servicesService: ServicesService,
  ) {}

  @Get('pending')
  @Roles(UserRole.ADMIN)
  @ApiOperation({ summary: 'Listar conductores pendientes de aprobación' })
  getPending() {
    return this.usersService.listDrivers(false);
  }

  @Get('approved')
  @Roles(UserRole.ADMIN)
  @ApiOperation({ summary: 'Listar conductores aprobados' })
  getApproved() {
    return this.usersService.listDrivers(true);
  }

  @Patch(':id/approval')
  @Roles(UserRole.ADMIN)
  @ApiOperation({ summary: 'Aprobar o revocar a un conductor' })
  setApproval(@Param('id') id: string, @Body() dto: UpdateApprovalDto) {
    return this.servicesService.setDriverApproval(id, dto.approved, dto.vehiclePlate);
  }

  @Get(':id/documents/:kind')
  @Roles(UserRole.ADMIN)
  @Header('Cache-Control', 'no-store')
  @ApiOperation({ summary: 'Ver la foto de un documento de un conductor' })
  async getDocument(@Param('id') id: string, @Param('kind', new ParseEnumPipe(DocumentKind)) kind: DocumentKind) {
    const { content, type } = await this.usersService.readDocument(id, kind);
    return new StreamableFile(content, { type });
  }

  @Patch(':id/documents/:kind')
  @Roles(UserRole.ADMIN)
  @ApiOperation({ summary: 'Pedir al conductor que envíe otra foto de un documento' })
  reviewDocument(
    @Param('id') id: string,
    @Param('kind', new ParseEnumPipe(DocumentKind)) kind: DocumentKind,
    @Body() { problem, uploadedAt }: ReviewDocumentDto,
  ) {
    return this.usersService.reportDocumentProblem(id, kind, problem, uploadedAt);
  }

  @Get('me')
  async getMe(@CurrentUser() user: AuthenticatedUser) {
    return this.usersService.getDriverProfile(user.userId);
  }

  @Put('me')
  async updateMe(@CurrentUser() user: AuthenticatedUser, @Body() dto: UpdateDriverDto) {
    return this.usersService.updateDriverProfile(user.userId, dto);
  }

  @Put('me/vehicle')
  @ApiOperation({ summary: 'Cambiar de vehículo; la cuenta vuelve a revisión' })
  changeVehicle(@CurrentUser() user: AuthenticatedUser, @Body() dto: ChangeVehicleDto) {
    return this.servicesService.changeDriverVehicle(user.userId, dto);
  }

  @Patch('me/availability')
  async setAvailability(
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: UpdateAvailabilityDto,
  ) {
    return this.servicesService.setDriverAvailability(user.userId, dto.available);
  }

  @Post('me/documents')
  @UseInterceptors(FilesInterceptor('files', 5, {
    storage: multer.memoryStorage(),
    limits: { fileSize: MAX_PHOTO_BYTES },
    fileFilter: (_req, file, cb) =>
      DOCUMENT_TYPES.includes(file.mimetype)
        ? cb(null, true)
        : cb(new BadRequestException('Only JPEG, PNG or PDF files are allowed'), false),
  }))
  async uploadDocuments(@CurrentUser() user: AuthenticatedUser, @UploadedFiles() files: Express.Multer.File[]) {
    return this.usersService.addDocuments(user.userId, files || []);
  }

  @Put('me/documents/:kind')
  @UseInterceptors(FileInterceptor('file', {
    storage: multer.memoryStorage(),
    limits: { fileSize: MAX_PHOTO_BYTES },
  }))
  @ApiOperation({ summary: 'Enviar la foto de un documento; reemplaza la anterior' })
  async setDocument(
    @CurrentUser() user: AuthenticatedUser,
    @Param('kind', new ParseEnumPipe(DocumentKind)) kind: DocumentKind,
    @UploadedFile() file?: Express.Multer.File,
  ) {
    return this.usersService.setDocument(user.userId, kind, file?.buffer);
  }

  @Get('me/history')
  async getHistory(@CurrentUser() user: AuthenticatedUser, @Query('limit') limit?: string) {
    const l = Math.min(100, Number(limit) || 20);
    return this.usersService.getDriverHistory(user.userId, l);
  }
}

