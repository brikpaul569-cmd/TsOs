import { Logger } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { InjectModel } from '@nestjs/mongoose';
import {
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
  OnGatewayConnection,
  OnGatewayInit,
  MessageBody,
  ConnectedSocket,
} from '@nestjs/websockets';
import { Model, Types } from 'mongoose';
import { Server, Socket } from 'socket.io';
import { UserRole } from '@trasteos/shared';
import type {
  SocketClientToServerEvents,
  SocketServerToClientEvents,
  ServiceStatusPayload,
  DriverAssignedPayload,
  DriverOfferPayload,
  DriverLocationPayload,
  AssignmentBatchPayload,
  DriverAvailabilityPayload,
} from '@trasteos/shared';
import { User } from '../users/schemas/user.schema';
import { Service } from './schemas/service.schema';
import { canViewService } from './service-access';
import { AuthenticatedUser } from '../auth/interfaces/authenticated-user.interface';
import { JwtPayload } from '../auth/interfaces/jwt-payload.interface';

type AppSocket = Socket<SocketClientToServerEvents, SocketServerToClientEvents>;

/** Acknowledgement returned to the client for join requests. */
export interface JoinAck {
  ok: boolean;
  error?: string;
}

const FORBIDDEN: JoinAck = { ok: false, error: 'Forbidden' };

@WebSocketGateway({
  cors: {
    origin: '*',
  },
})
export class ServicesGateway implements OnGatewayInit, OnGatewayConnection {
  @WebSocketServer()
  server: Server<SocketClientToServerEvents, SocketServerToClientEvents>;

  private readonly logger = new Logger(ServicesGateway.name);

  constructor(
    private readonly jwtService: JwtService,
    @InjectModel(Service.name)
    private readonly serviceModel: Model<Service>,
    @InjectModel(User.name)
    private readonly userModel: Model<User>,
  ) {}

  /** Rejects any handshake that does not carry a valid JWT (auth.token or Authorization header). */
  afterInit(server: Server) {
    server.use((socket, next) => {
      const user = this.authenticate(socket);
      if (!user) {
        next(new Error('Unauthorized'));
        return;
      }
      socket.data.user = user;
      next();
    });
  }

  async handleConnection(client: AppSocket) {
    const user = client.data?.user as AuthenticatedUser | undefined;
    if (user) client.join(this.getUserRoom(user.userId));
    this.logger.log(`Client connected: ${client.id} (user ${client.data?.user?.userId})`);
    // The token may be older than the deletion of the account. If it cannot be checked, the
    // connection stays: such an account has no trips left to hear about.
    const deleted = user && await this.userModel.exists({ _id: user.userId, deletedAt: { $ne: null } }).catch(() => null);
    if (deleted) client.disconnect(true);
  }

  /** Closes every connection of a user whose account no longer exists. */
  disconnectUser(userId: string) {
    this.server.in(this.getUserRoom(userId)).disconnectSockets(true);
  }

  @SubscribeMessage('joinService')
  async handleJoinService(@MessageBody() serviceId: string, @ConnectedSocket() client: AppSocket): Promise<JoinAck> {
    const user = client.data?.user as AuthenticatedUser | undefined;
    if (!user || typeof serviceId !== 'string' || !Types.ObjectId.isValid(serviceId)) {
      return FORBIDDEN;
    }

    const service = await this.serviceModel.findById(serviceId).select('userId driverId').lean().exec();
    if (!service || !canViewService(user, service)) {
      this.logger.warn(`Client ${client.id} denied service room ${serviceId}`);
      return FORBIDDEN;
    }

    client.join(serviceId);
    this.logger.log(`Client ${client.id} joined service room ${serviceId}`);
    return { ok: true };
  }

  @SubscribeMessage('joinDriver')
  handleJoinDriver(@MessageBody() driverId: string, @ConnectedSocket() client: AppSocket): JoinAck {
    const user = client.data?.user as AuthenticatedUser | undefined;
    if (!user || user.role !== UserRole.DRIVER || driverId !== user.userId) {
      this.logger.warn(`Client ${client.id} denied driver room ${driverId}`);
      return FORBIDDEN;
    }

    client.join(this.getDriverRoom(driverId));
    this.logger.log(`Client ${client.id} joined driver room ${driverId}`);
    return { ok: true };
  }

  private authenticate(socket: Socket): AuthenticatedUser | null {
    const token = this.extractToken(socket);
    if (!token) {
      return null;
    }
    try {
      const payload = this.jwtService.verify<JwtPayload>(token);
      if (!payload?.sub || !payload.email || !payload.role) {
        return null;
      }
      return { userId: payload.sub, email: payload.email, role: payload.role };
    } catch {
      return null;
    }
  }

  private extractToken(socket: Socket): string | null {
    const authToken = socket.handshake?.auth?.token;
    if (typeof authToken === 'string' && authToken.length > 0) {
      return authToken;
    }
    const header = socket.handshake?.headers?.authorization;
    if (typeof header === 'string' && header.startsWith('Bearer ')) {
      return header.slice('Bearer '.length);
    }
    return null;
  }

  broadcastServiceUpdate(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('serviceUpdated', payload);
  }

  /** Also reaches the driver's own room: they may not have the trip open. */
  broadcastCancelledByClient(serviceId: string, driverId: string | undefined, payload: ServiceStatusPayload) {
    const rooms = driverId ? [serviceId, this.getDriverRoom(driverId)] : [serviceId];
    this.server.to(rooms).emit('serviceUpdated', payload);
  }

  /** Stops sending a service to a driver who no longer has it. */
  removeDriverFromService(serviceId: string, driverId: string) {
    this.server.in(this.getUserRoom(driverId)).socketsLeave(serviceId);
  }

  /** Every connection of a user, whatever rooms the app chose to join. */
  private getUserRoom(userId: string): string {
    return `user:${userId}`;
  }

  broadcastDriverAssigned(serviceId: string, payload: DriverAssignedPayload) {
    this.server.to(serviceId).emit('driverAssigned', payload);
  }

  broadcastDriverAccepted(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('driverAccepted', payload);
  }

  broadcastDriverArrived(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('driverArrived', payload);
  }

  broadcastLoadingStarted(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('loadingStarted', payload);
  }

  broadcastInTransit(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('inTransit', payload);
  }

  broadcastUnloadingStarted(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('unloadingStarted', payload);
  }

  broadcastServiceCompleted(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('serviceCompleted', payload);
  }

  broadcastDriverLocation(serviceId: string, payload: DriverLocationPayload) {
    this.server.to(serviceId).emit('driverLocation', payload);
  }

  sendDriverOffer(driverId: string, payload: DriverOfferPayload) {
    this.server.to(this.getDriverRoom(driverId)).emit('driver:offerReceived', payload);
  }

  broadcastDriverOfferExpired(driverId: string, payload: AssignmentBatchPayload) {
    this.server.to(this.getDriverRoom(driverId)).emit('driver:offerExpired', payload);
  }

  broadcastDriverOfferTaken(driverId: string, payload: AssignmentBatchPayload) {
    this.server.to(this.getDriverRoom(driverId)).emit('driver:offerTaken', payload);
  }

  broadcastBatchExpanded(serviceId: string, payload: AssignmentBatchPayload) {
    this.server.to(serviceId).emit('service:batchExpanded', payload);
  }

  broadcastNoDriversAvailable(serviceId: string, payload: AssignmentBatchPayload) {
    this.server.to(serviceId).emit('service:noDriversAvailable', payload);
    this.server.to(serviceId).emit('serviceUpdated', {
      serviceId,
      status: payload.status,
      event: 'service:noDriversAvailable',
    });
  }

  broadcastCanceledByTimeout(serviceId: string, payload: AssignmentBatchPayload) {
    this.server.to(serviceId).emit('service:canceledByTimeout', payload);
    this.server.to(serviceId).emit('serviceUpdated', {
      serviceId,
      status: payload.status,
      event: 'service:canceledByTimeout',
    });
  }

  broadcastDriverAvailabilityChanged(driverId: string, payload: DriverAvailabilityPayload) {
    this.server.to(this.getDriverRoom(driverId)).emit('driver:availabilityChanged', payload);
  }

  private getDriverRoom(driverId: string) {
    return `driver:${driverId}`;
  }
}
