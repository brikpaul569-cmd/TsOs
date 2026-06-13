import { Injectable, OnModuleInit, Logger } from '@nestjs/common';
import { UsersService } from './users.service';

@Injectable()
export class UsersSeedService implements OnModuleInit {
    private readonly logger = new Logger(UsersSeedService.name);

    constructor(private readonly usersService: UsersService) { }

    async onModuleInit() {
        this.logger.log('Verificando necesidad de inyectar usuarios de prueba...');
        await this.seed();
    }

    private async seed() {
        try {
            const existingDriver = await this.usersService.findByEmail('driver@test.com');
            if (existingDriver) {
                this.logger.log('🌱 Los usuarios de prueba ya existen en MongoDB Atlas.');
                return;
            }

            this.logger.log('🚀 Iniciando inyección automática de usuarios...');

            await this.usersService.create({
                name: 'Usuario Demo',
                email: 'user@test.com',
                password: 'password123',
                phone: '3001112233',
                role: 'USER',
            });

            await this.usersService.create({
                name: 'Conductor Demo',
                email: 'driver@test.com',
                password: 'password123',
                phone: '3104445566',
                role: 'DRIVER',
                vehicle: { plate: 'TR-123', brand: 'Hino', model: '2024' },
                vehicleType: 'MEDIANO',
            });

            this.logger.log('✅ Usuarios inyectados correctamente.');
        } catch (error) {
            this.logger.error('❌ Error durante la inyección:', error);
        }
    }
}