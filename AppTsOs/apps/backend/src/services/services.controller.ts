import {
  Body, Controller, Delete, Get, Header, HttpCode, Param, Patch, Post, StreamableFile, UploadedFile, UseGuards, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import * as multer from 'multer';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { AssignDriverDto } from './dto/assign-driver.dto';
import { CreateServiceDto } from './dto/create-service.dto';
import { DriverCancelDto } from './dto/driver-cancel.dto';
import { DriverResponseDto } from './dto/driver-response.dto';
import { QuoteServiceDto } from './dto/quote-service.dto';
import { RateServiceDto } from './dto/rate-service.dto';
import { RetrySearchDto } from './dto/retry-search.dto';
import { SearchDriversDto } from './dto/search-drivers.dto';
import { UpdateDriverLocationDto } from './dto/update-driver-location.dto';
import { CreateReportDto } from './dto/report.dto';
import { RatingsService } from './ratings.service';
import { ReportsService } from './reports.service';
import { ServicesService } from './services.service';
import { TripPhotosService } from './trip-photos.service';
import { MAX_PHOTO_BYTES } from '../storage/file-storage';
import { UpdateServiceStatusDto } from './dto/update-service-status.dto';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { UserRole } from '@trasteos/shared';
import { QuoteResponseDto, DriverSearchResultDto } from './dto/search-response.dto';

@ApiTags('services')
@ApiBearerAuth('access-token')
@Controller('services')
export class ServicesController {
  constructor(
    private readonly servicesService: ServicesService,
    private readonly ratingsService: RatingsService,
    private readonly reportsService: ReportsService,
    private readonly tripPhotosService: TripPhotosService,
  ) {}

  @Post('search-drivers')
  @ApiOperation({ summary: 'Buscar conductores cercanos para un servicio' })
  @ApiResponse({ status: 201, description: 'Lista de conductores encontrada', type: [DriverSearchResultDto] })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.USER)
  searchDrivers(@Body() searchDriversDto: SearchDriversDto) {
    return this.servicesService.searchDrivers(searchDriversDto);
  }

  @Post(':id/assign-driver')
  @ApiOperation({ summary: 'Asignar un conductor a un servicio' })
  @ApiResponse({ status: 200, description: 'Conductor asignado correctamente' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.ADMIN)
  assignDriver(
    @Param('id') id: string,
    @Body() assignDriverDto: AssignDriverDto,
  ) {
    return this.servicesService.assignDriver(id, assignDriverDto.driverId);
  }

  @Post(':id/start-driver-search')
  @ApiOperation({ summary: 'Iniciar búsqueda automática de conductor por lotes' })
  @ApiResponse({ status: 200, description: 'Búsqueda automática iniciada' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.USER, UserRole.ADMIN)
  startDriverSearch(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.startDriverSearch(id, user);
  }

  @Post('quote')
  @ApiOperation({ summary: 'Cotizar un servicio según origen, destino y tipo de vehículo' })
  @ApiResponse({ status: 201, description: 'Cotización calculada', type: QuoteResponseDto })
  @UseGuards(JwtAuthGuard)
  quote(@Body() quoteServiceDto: QuoteServiceDto) {
    return this.servicesService.quote(quoteServiceDto);
  }

  @Post('driver/location')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  updateDriverLocation(
    @CurrentUser() user: AuthenticatedUser,
    @Body() updateDriverLocationDto: UpdateDriverLocationDto,
  ) {
    const coords = updateDriverLocationDto.origin.coordinates as [number, number];
    return this.servicesService.updateDriverLocation(
      user.userId,
      coords,
      updateDriverLocationDto.serviceId,
      {
        heading: updateDriverLocationDto.heading,
        speed: updateDriverLocationDto.speed,
        isActive: updateDriverLocationDto.isActive,
      },
    );
  }

  @Post()
  @ApiOperation({ summary: 'Crear un nuevo servicio' })
  @ApiResponse({ status: 201, description: 'Servicio creado correctamente' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.USER)
  create(@CurrentUser() user: AuthenticatedUser, @Body() createServiceDto: CreateServiceDto) {
    return this.servicesService.create(user.userId, createServiceDto);
  }

  @Get()
  @ApiBearerAuth('access-token')
  @ApiOperation({ summary: 'Listar los servicios visibles para el usuario (propios, asignados o todos si es admin)' })
  @ApiResponse({ status: 200, description: 'Servicios listados correctamente' })
  @UseGuards(JwtAuthGuard)
  findAll(@CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.findAll(user);
  }

  @Get('open')
  @ApiOperation({ summary: 'Trasteos programados que el conductor puede reservar, sin datos del cliente' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  findOpen(@CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.findOpenForDriver(user.userId);
  }

  @Post(':id/book')
  @HttpCode(200)
  @ApiOperation({ summary: 'Reservar un trasteo programado' })
  @ApiResponse({ status: 409, description: 'Ya lo tomó otro conductor o se cruza con otra reserva' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  book(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.bookScheduled(id, user.userId);
  }

  @Delete(':id/book')
  @ApiOperation({ summary: 'Devolver un trasteo reservado para que lo tome otro conductor' })
  @ApiResponse({ status: 409, description: 'No está reservado por este conductor' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  giveBack(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.giveBackBooking(id, user.userId);
  }

  @Get(':id')
  @ApiBearerAuth('access-token')
  @ApiOperation({ summary: 'Obtener un servicio por ID (dueño, conductor asignado o admin)' })
  @ApiResponse({ status: 200, description: 'Servicio encontrado' })
  @ApiResponse({ status: 403, description: 'Sin acceso a este servicio' })
  @UseGuards(JwtAuthGuard)
  async findOne(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    const details = await this.servicesService.getServiceDetails(id, user);
    const [myRating, reported, photos] = await Promise.all([
      this.ratingsService.starsGivenBy(user.userId, id),
      this.reportsService.isOpen(id, user.userId),
      this.tripPhotosService.list(id),
    ]);
    return { ...details, myRating, reported, photos };
  }

  @Post(':id/photos')
  @ApiOperation({ summary: 'Agregar una foto de la carga, al cargar o al entregar' })
  @ApiResponse({ status: 409, description: 'No es el momento, o ya se agregaron 6' })
  @UseGuards(JwtAuthGuard)
  @UseInterceptors(FileInterceptor('file', { storage: multer.memoryStorage(), limits: { fileSize: MAX_PHOTO_BYTES } }))
  addPhoto(
    @Param('id') id: string,
    @CurrentUser() user: AuthenticatedUser,
    @UploadedFile() file?: Express.Multer.File,
  ) {
    return this.tripPhotosService.add(id, user, file?.buffer);
  }

  @Get(':id/photos/:photoId')
  @Header('Cache-Control', 'no-store')
  @ApiOperation({ summary: 'Ver una foto de la carga' })
  @UseGuards(JwtAuthGuard)
  async getPhoto(@Param('id') id: string, @Param('photoId') photoId: string, @CurrentUser() user: AuthenticatedUser) {
    const { content, type } = await this.tripPhotosService.read(id, photoId, user);
    return new StreamableFile(content, { type });
  }

  @Get(':id/driver-photo')
  @Header('Cache-Control', 'no-store')
  @ApiOperation({ summary: 'Ver la foto del conductor de este trasteo' })
  @UseGuards(JwtAuthGuard)
  async getDriverPhoto(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    const { content, type } = await this.tripPhotosService.readDriver(id, user);
    return new StreamableFile(content, { type });
  }

  @Patch(':id/status')
  @ApiOperation({ summary: 'Actualizar el estado de un servicio' })
  @ApiResponse({ status: 200, description: 'Estado de servicio actualizado' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER, UserRole.ADMIN)
  updateStatus(
    @Param('id') id: string,
    @Body() updateServiceStatusDto: UpdateServiceStatusDto,
    @CurrentUser() user: AuthenticatedUser,
  ) {
    return this.servicesService.updateStatus(id, updateServiceStatusDto, user);
  }

  @Post(':id/cancel')
  @HttpCode(200)
  @ApiOperation({ summary: 'Cancelar un servicio propio antes de que empiece la carga' })
  @ApiResponse({ status: 200, description: 'Servicio cancelado (o ya lo estaba)' })
  @ApiResponse({ status: 409, description: 'La carga ya empezó o el servicio ya terminó' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.USER)
  cancel(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.cancelByClient(id, user);
  }

  @Post(':id/driver-cancel')
  @HttpCode(200)
  @ApiOperation({ summary: 'Dejar un viaje antes de la carga; según el motivo se busca otro conductor o termina' })
  @ApiResponse({ status: 409, description: 'La carga ya empezó, o falta marcar la llegada para reportar ausencia' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  driverCancel(
    @Param('id') id: string,
    @CurrentUser() user: AuthenticatedUser,
    @Body() { reason }: DriverCancelDto,
  ) {
    return this.servicesService.cancelByDriver(id, user, reason);
  }

  @Post(':id/payment-received')
  @HttpCode(200)
  @ApiOperation({ summary: 'Confirmar que el cliente pagó al conductor' })
  @ApiResponse({ status: 409, description: 'El trasteo no ha terminado' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  paymentReceived(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser) {
    return this.servicesService.confirmPayment(id, user);
  }

  @Post(':id/rating')
  @HttpCode(200)
  @ApiOperation({ summary: 'Calificar a la otra parte de un trasteo terminado' })
  @ApiResponse({ status: 409, description: 'El trasteo no ha terminado' })
  @UseGuards(JwtAuthGuard)
  async rate(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser, @Body() rateServiceDto: RateServiceDto) {
    return this.ratingsService.rate(await this.servicesService.findOne(id), user, rateServiceDto);
  }

  @Post(':id/retry')
  @HttpCode(200)
  @ApiOperation({ summary: 'Volver a buscar conductor, o programarlo, cuando no se encontró ninguno' })
  @ApiResponse({ status: 409, description: 'No terminó por falta de conductor, o fue hace más de un día' })
  @UseGuards(JwtAuthGuard)
  retry(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser, @Body() { scheduledAt }: RetrySearchDto) {
    return this.servicesService.retrySearch(id, user, scheduledAt);
  }

  @Post(':id/report')
  @HttpCode(200)
  @ApiOperation({ summary: 'Avisar al administrador de un problema con un trasteo propio' })
  @ApiResponse({ status: 409, description: 'Todavía no tiene conductor' })
  @UseGuards(JwtAuthGuard)
  async report(@Param('id') id: string, @CurrentUser() user: AuthenticatedUser, @Body() dto: CreateReportDto) {
    return this.reportsService.create(await this.servicesService.findOne(id), user, dto);
  }

  @Post(':id/driver-response')
  @ApiOperation({ summary: 'Responder una oferta como conductor (aceptar o rechazar)' })
  @ApiResponse({ status: 200, description: 'Respuesta del conductor procesada' })
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DRIVER)
  driverResponse(
    @Param('id') id: string,
    @CurrentUser() user: AuthenticatedUser,
    @Body() driverResponseDto: DriverResponseDto,
  ) {
    return this.servicesService.driverResponse(id, user.userId, driverResponseDto.accept);
  }
}
