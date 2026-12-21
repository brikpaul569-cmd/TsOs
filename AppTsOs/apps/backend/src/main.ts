import { INestApplication, ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import { AppModule } from './app.module';
import { ConfigService } from '@nestjs/config';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import helmet from 'helmet';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  const configService = app.get(ConfigService);
  const port = configService.get<number>('PORT') || 3000;

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  // Behind a proxy (Render: TRUST_PROXY_HOPS=1) rate limiting must see the real client IP.
  const proxyHops = configService.get<string>('TRUST_PROXY_HOPS');
  app.set('trust proxy', Number(proxyHops ?? 0));
  if (proxyHops === undefined && configService.get<string>('NODE_ENV') === 'production') {
    console.warn('[Trasteos Backend] TRUST_PROXY_HOPS is not set: behind a proxy, all users share one login rate limit');
  }

  app.use(helmet());

  // The mobile app does not need CORS; browsers do. Restrict with CORS_ORIGINS=a,b in production.
  const corsOrigins = configService.get<string>('CORS_ORIGINS');
  app.enableCors({ origin: corsOrigins ? corsOrigins.split(',').map((o) => o.trim()) : '*' });

  // Lets Mongo and the socket server close cleanly on redeploys.
  app.enableShutdownHooks();

  if (configService.get<string>('NODE_ENV') !== 'production') {
    setupSwagger(app);
  }

  await app.listen(port, '0.0.0.0');
  console.log(`[Trasteos Backend] Server running on port: ${port}`);
}

function setupSwagger(app: INestApplication) {
  const swaggerConfig = new DocumentBuilder()
    .setTitle('Trasteos API')
    .setDescription('API docs for Trasteos backend')
    .setVersion('1.0')
    .addBearerAuth({ type: 'http', scheme: 'bearer', bearerFormat: 'JWT' }, 'access-token')
    .build();

  const document = SwaggerModule.createDocument(app, swaggerConfig);
  SwaggerModule.setup('api-docs', app, document);
}
bootstrap();
