CREATE TABLE "rate_limits" (
	"id" text PRIMARY KEY,
	"key" text NOT NULL UNIQUE,
	"count" integer NOT NULL,
	"last_request" bigint NOT NULL
);
--> statement-breakpoint
ALTER TABLE "task_note_links" DROP CONSTRAINT "task_note_links_task_id_tasks_id_fkey";--> statement-breakpoint
ALTER TABLE "task_note_links" DROP CONSTRAINT "task_note_links_note_id_notes_id_fkey";--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_task_same_project_fkey" FOREIGN KEY ("task_id","project_id") REFERENCES "tasks"("id","project_id");--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_note_same_project_fkey" FOREIGN KEY ("note_id","project_id") REFERENCES "notes"("id","project_id");