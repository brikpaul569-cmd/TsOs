import { Body, Controller, Get, HttpCode, Patch, Post, Put, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { ThrottlerGuard } from '@nestjs/throttler';
import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { AccountService } from './account.service';
import { DeleteAccountDto } from './dto/delete-account.dto';
import { SavedPlacesDto } from './dto/saved-places.dto';
import { UpdateAccountDto } from './dto/update-account.dto';

@ApiTags('account')
@ApiBearerAuth('access-token')
@Controller('account')
export class AccountController {
  constructor(private readonly accountService: AccountService) {}

  @Patch()
  @UseGuards(JwtAuthGuard)
  @ApiOperation({ summary: 'Cambiar el teléfono propio' })
  update(@CurrentUser() user: AuthenticatedUser, @Body() { phone }: UpdateAccountDto) {
    return this.accountService.changePhone(user.userId, phone);
  }

  @Get('places')
  @UseGuards(JwtAuthGuard)
  @ApiOperation({ summary: 'Direcciones guardadas' })
  places(@CurrentUser() user: AuthenticatedUser) {
    return this.accountService.places(user.userId);
  }

  @Put('places')
  @UseGuards(JwtAuthGuard)
  @ApiOperation({ summary: 'Reemplazar las direcciones guardadas' })
  savePlaces(@CurrentUser() user: AuthenticatedUser, @Body() { places }: SavedPlacesDto) {
    return this.accountService.savePlaces(user.userId, places);
  }

  @Post('delete')
  @HttpCode(200)
  @UseGuards(ThrottlerGuard, JwtAuthGuard)
  @ApiOperation({ summary: 'Eliminar la cuenta propia y sus datos personales. No se puede deshacer' })
  delete(@CurrentUser() user: AuthenticatedUser, @Body() { password }: DeleteAccountDto) {
    return this.accountService.delete(user, password);
  }
}
