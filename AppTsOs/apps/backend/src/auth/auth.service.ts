import { BadRequestException, ConflictException, Injectable, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectModel } from '@nestjs/mongoose';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { Model } from 'mongoose';
import { UserRole, AuthUserResponse, AuthResponse } from '@trasteos/shared';
import { LoginDto } from './dto/login.dto';
import { RegisterDriverDto } from './dto/register-driver.dto';
import { RegisterUserDto } from './dto/register-user.dto';
import { AuthenticatedUser } from './interfaces/authenticated-user.interface';
import { JwtPayload } from './interfaces/jwt-payload.interface';
import { User } from '../users/schemas/user.schema';

@Injectable()
export class AuthService {
  private readonly saltRounds = 12;

  constructor(
    @InjectModel(User.name) private readonly userModel: Model<User>,
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
  ) {}

  async registerUser(registerUserDto: RegisterUserDto): Promise<AuthResponse> {
    const requestedRole = registerUserDto.role;
    if (requestedRole && requestedRole !== UserRole.USER) {
      throw new BadRequestException('Role is not allowed for this endpoint');
    }

    await this.ensureEmailIsAvailable(registerUserDto.email);

    const passwordHash = await bcrypt.hash(registerUserDto.password, this.saltRounds);
    const createdUser = await this.createUser({
      ...registerUserDto,
      email: registerUserDto.email.toLowerCase().trim(),
      passwordHash,
      role: UserRole.USER,
      isApproved: false,
      isActiveDriver: false,
      lastLocation: {
        type: 'Point',
        coordinates: [0, 0] as [number, number],
      },
    });

    return this.buildAuthResponse(createdUser);
  }

  async registerDriver(registerDriverDto: RegisterDriverDto): Promise<AuthResponse> {
    await this.ensureEmailIsAvailable(registerDriverDto.email);

    const passwordHash = await bcrypt.hash(registerDriverDto.password, this.saltRounds);
    const createdDriver = await this.createUser({
      ...registerDriverDto,
      email: registerDriverDto.email.toLowerCase().trim(),
      passwordHash,
      role: UserRole.DRIVER,
      vehicleType: registerDriverDto.vehicleType,
      vehicleColor: registerDriverDto.vehicleColor,
      cargoCapacity: registerDriverDto.cargoCapacity,
      vehiclePlate: registerDriverDto.vehicle?.plate?.trim().toUpperCase(),
      vehicleBrand: registerDriverDto.vehicle?.brand?.trim(),
      available: false,
      rating: 0,
      isApproved: false,
      isActiveDriver: false,
      lastLocation: {
        type: 'Point',
        coordinates: [0, 0] as [number, number],
      },
    });

    return this.buildAuthResponse(createdDriver);
  }

  async login(loginDto: LoginDto): Promise<AuthResponse> {
    const normalizedEmail = loginDto.email.toLowerCase().trim();
    const user = await this.userModel.findOne({ email: normalizedEmail, deletedAt: null }).select('+passwordHash');
    if (!user) {
      throw new UnauthorizedException('Invalid credentials');
    }

    const isPasswordValid = await bcrypt.compare(loginDto.password, user.passwordHash);
    if (!isPasswordValid) {
      throw new UnauthorizedException('Invalid credentials');
    }

    return this.buildAuthResponse(user);
  }

  /** The token only holds who they are; everything else may have changed since they signed in. */
  async profile(actor: AuthenticatedUser): Promise<AuthUserResponse & AuthenticatedUser> {
    const user = await this.userModel.findById(actor.userId).exec();
    if (!user) {
      throw new UnauthorizedException('Tu cuenta ya no existe');
    }
    return { ...this.toUserResponse(user), userId: actor.userId };
  }

  private async ensureEmailIsAvailable(email: string): Promise<void> {
    const normalizedEmail = email.toLowerCase().trim();
    const existingUser = await this.userModel.exists({ email: normalizedEmail });
    if (existingUser) {
      throw new ConflictException('Email is already registered');
    }
  }

  /** The unique index is the real guard: two simultaneous sign-ups both pass the check above. */
  private async createUser(data: Record<string, unknown>): Promise<User> {
    try {
      return await this.userModel.create(data);
    } catch (err) {
      if ((err as { code?: number }).code === 11000) {
        throw new ConflictException('Email is already registered');
      }
      throw err;
    }
  }

  private async buildAuthResponse(user: User): Promise<AuthResponse> {
    const payload: JwtPayload = {
      sub: user._id.toString(),
      email: user.email,
      role: user.role,
    };

    const accessToken = await this.jwtService.signAsync(payload, {
      secret: this.configService.get<string>('JWT_SECRET'),
      expiresIn: (this.configService.get<string>('JWT_EXPIRES_IN') ?? '7d') as any,
    });


    return {
      accessToken,
      userId: user._id.toString(),
      user: this.toUserResponse(user),
    };
  }

  private toUserResponse(user: User): AuthUserResponse {
    return {
      id: user._id.toString(),
      name: user.name,
      email: user.email,
      phone: user.phone,
      role: user.role,
      isApproved: user.isApproved,
      isActiveDriver: user.isActiveDriver,
      vehicle: user.vehicle,
      vehicleType: user.vehicleType,
      vehiclePlate: user.vehiclePlate,
      vehicleBrand: user.vehicleBrand,
      vehicleColor: user.vehicleColor,
      cargoCapacity: user.cargoCapacity,
      available: user.available,
      rating: user.rating,
      documentsToResend: user.documents?.filter((document) => document.problem).length ?? 0,
    };
  }
}
