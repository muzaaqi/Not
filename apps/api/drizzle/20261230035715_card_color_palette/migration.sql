CREATE TYPE "card_color" AS ENUM('slate', 'lavender', 'sky', 'sage', 'amber', 'rose');--> statement-breakpoint
ALTER TABLE "notes" ADD COLUMN "color" "card_color";--> statement-breakpoint
ALTER TABLE "projects" ADD COLUMN "color" "card_color";--> statement-breakpoint
ALTER TABLE "tasks" ADD COLUMN "color" "card_color";