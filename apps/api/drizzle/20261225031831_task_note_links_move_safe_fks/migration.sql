ALTER TABLE "task_note_links" DROP CONSTRAINT "task_note_links_task_same_project_fkey";--> statement-breakpoint
ALTER TABLE "task_note_links" DROP CONSTRAINT "task_note_links_note_same_project_fkey";--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_task_id_tasks_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id");--> statement-breakpoint
ALTER TABLE "task_note_links" ADD CONSTRAINT "task_note_links_note_id_notes_id_fkey" FOREIGN KEY ("note_id") REFERENCES "notes"("id");