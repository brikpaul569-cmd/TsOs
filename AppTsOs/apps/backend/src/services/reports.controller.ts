import { Body, Controller, Get, Param, Patch, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { UserRole } from '@trasteos/shared';
import { Roles } from '../auth/decorators/roles.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { ResolveReportDto } from './dto/report.dto';
import { ReportsService } from './reports.service';

@ApiTags('reports')
@ApiBearerAuth('access-token')
@Controller('reports')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.ADMIN)
export class ReportsController {
  constructor(private readonly reportsService: ReportsService) {}

  @Get()
  @ApiOperation({ summary: 'Problemas reportados sin resolver, del más antiguo al más reciente' })
  listOpen() {
    return this.reportsService.listOpen();
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Marcar un problema como resuelto' })
  resolve(@Param('id') id: string, @Body() { reportedAt }: ResolveReportDto) {
    return this.reportsService.resolve(id, reportedAt);
  }
}
