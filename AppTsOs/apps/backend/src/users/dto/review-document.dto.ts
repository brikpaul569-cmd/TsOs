import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsDate, IsEnum } from 'class-validator';
import { DocumentProblem } from '@trasteos/shared';

export class ReviewDocumentDto {
  @ApiProperty({ enum: DocumentProblem })
  @IsEnum(DocumentProblem)
  problem: DocumentProblem;

  @ApiProperty({ description: 'De la foto que se revisó: si ya hay otra, no se cambia nada' })
  @Type(() => Date)
  @IsDate()
  uploadedAt: Date;
}
