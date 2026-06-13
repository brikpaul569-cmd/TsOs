import { Logger } from '@nestjs/common';
import { SubscribeMessage, WebSocketGateway, WebSocketServer, OnGatewayConnection, MessageBody, ConnectedSocket } from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';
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

@WebSocketGateway({
  cors: {
    origin: '*',
  },
})
export class ServicesGateway implements OnGatewayConnection {
  @WebSocketServer()
  server: Server<SocketClientToServerEvents, SocketServerToClientEvents>;

  private readonly logger = new Logger(ServicesGateway.name);

  handleConnection(client: Socket<SocketClientToServerEvents, SocketServerToClientEvents>) {
    this.logger.log(`Client connected: ${client.id}`);
  }

  @SubscribeMessage('joinService')
  handleJoinService(@MessageBody() serviceId: string, @ConnectedSocket() client: Socket<SocketClientToServerEvents, SocketServerToClientEvents>) {
    client.join(serviceId);
    this.logger.log(`Client ${client.id} joined service room ${serviceId}`);
  }

  @SubscribeMessage('joinDriver')
  handleJoinDriver(@MessageBody() driverId: string, @ConnectedSocket() client: Socket<SocketClientToServerEvents, SocketServerToClientEvents>) {
    client.join(this.getDriverRoom(driverId));
    this.logger.log(`Client ${client.id} joined driver room ${driverId}`);
  }

  broadcastServiceUpdate(serviceId: string, payload: ServiceStatusPayload) {
    this.server.to(serviceId).emit('serviceUpdated', payload);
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
