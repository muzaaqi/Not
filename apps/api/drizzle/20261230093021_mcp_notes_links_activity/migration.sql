ALTER TYPE "agent_activity_action" ADD VALUE 'update_note' BEFORE 'append_to_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'move_note' BEFORE 'link_task_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'restore_note_revision' BEFORE 'link_task_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'delete_note' BEFORE 'link_task_note';--> statement-breakpoint
ALTER TYPE "agent_activity_action" ADD VALUE 'unlink_task_note';